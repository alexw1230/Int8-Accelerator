`timescale 1ns / 1ps

//decode what the hazards and control need, and read the src regs from the reg file
//the ALU still decodes its own op
//a bubble (id_valid 0) uses nothing and writes nothing
module id_stage import isa_opcodes_pkg::*;(
    input logic clk, rst,
    input logic [31:0] id_instr,
    input logic id_valid,
    input logic wb_wr_en,
    input logic [4:0] wb_wr_addr,
    input logic [127:0] wb_wr_data,
    output logic [4:0] id_rs1_addr, id_rs2_addr, id_rs3_addr,
    output logic id_uses_rs1, id_uses_rs2, id_uses_rs3,
    output logic [127:0] id_rs1_data, id_rs2_data, id_rs3_data,
    output logic id_rs1_byp, id_rs2_byp, id_rs3_byp,
    output logic id_is_mul, // result is not ready until the end of MEM
    output logic id_rs1_late, // rs1 is an accumulator, needed in MEM and not in EX
    output logic id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch,
    output logic [14:0] id_imm,
    output logic id_write_en,
    output logic [4:0] id_dest_reg,
    output logic id_halt
);
    logic is_old, is_li, is_r4, is_r3, is_nop;
    logic is_dot; // DP4S or DP4SB
    logic is_old_op; // old and not a NOP
    logic [3:0] r3_op;
    logic rf_rs1_byp, rf_rs2_byp, rf_rs3_byp;

    //major opcode 0 is an old 25bit instruction
    assign is_old = id_valid && (id_instr[31:25] == OP_LEGACY);
    assign id_halt = id_valid && (id_instr[31:25] == OP_HALT);
    assign id_is_addi = id_valid && (id_instr[31:25] == OP_ADDI);
    assign id_is_load = id_valid && (id_instr[31:25] == OP_LD);
    assign id_is_store = id_valid && (id_instr[31:25] == OP_ST);
    assign id_is_rdcnt = id_valid && (id_instr[31:25] == OP_RDCNT);
    assign id_is_branch = id_valid && (id_instr[31:27] == 5'b00001); // BEQ BNE BLT BGE are 4 to 7
    assign is_dot = id_valid && (id_instr[31:26] == 6'b000100); // DP4S and DP4SB are 8 and 9

    //0- is LI, 10 is R4, 11 is R3, bits 18-15 pick the R3 op
    assign is_li = is_old && ~id_instr[24];
    assign is_r4 = is_old && (id_instr[24:23] == 2'b10);
    assign is_r3 = is_old && (id_instr[24:23] == 2'b11);
    assign r3_op = id_instr[18:15];
    assign is_nop = is_r3 && (r3_op == 4'b0000);
    assign is_old_op = is_old && ~is_nop;

    //a store or a branch has rs2 where the others have the low bits of the immediate, so its low bits are in the rd field
    assign id_imm = (id_is_store || id_is_branch) ? {id_instr[24:15], id_instr[4:0]} : id_instr[24:10];

    //LI reads its own rd through rs1, rs2 and rs3 are the raw fields
    assign id_rs1_addr = is_li ? id_instr[4:0] : id_instr[9:5];
    assign id_rs2_addr = id_instr[14:10];
    assign id_rs3_addr = id_instr[19:15];

    //every old op but nop reads rs1, and so does anything that adds an immediate to it or compares it
    assign id_uses_rs1 = is_old_op || id_is_addi || id_is_load || id_is_store || id_is_branch || is_dot;
    //only R4 and the dot products read rs3
    assign id_uses_rs3 = is_r4 || is_dot;

    //rs2 is read by every R4 op, the dot products, the R3 ops w/ 2 srcs, a store (the value to save) and a branch
    always_comb begin
        id_uses_rs2 = 1'b0;
        if (is_r4 || is_dot || id_is_store || id_is_branch) begin
            id_uses_rs2 = 1'b1;
        end else if (is_r3) begin
            case (r3_op)
                4'b0000: id_uses_rs2 = 1'b0; // NOP
                4'b0001: id_uses_rs2 = 1'b1; // ABSDB
                4'b0010: id_uses_rs2 = 1'b1; // AU
                4'b0011: id_uses_rs2 = 1'b0; // CNT1W
                4'b0100: id_uses_rs2 = 1'b1; // AHS
                4'b0101: id_uses_rs2 = 1'b1; // AND
                4'b0110: id_uses_rs2 = 1'b0; // BCW
                4'b0111: id_uses_rs2 = 1'b1; // MAXWS
                4'b1000: id_uses_rs2 = 1'b1; // MINWS
                4'b1001: id_uses_rs2 = 1'b1; // MLHU
                4'b1010: id_uses_rs2 = 1'b0; // MLHCU, rs2 field is const
                4'b1011: id_uses_rs2 = 1'b1; // OR
                4'b1100: id_uses_rs2 = 1'b0; // CNTLZ
                4'b1101: id_uses_rs2 = 1'b1; // ROTW
                4'b1110: id_uses_rs2 = 1'b1; // SFWU
                4'b1111: id_uses_rs2 = 1'b1; // SFHS
            endcase
        end
    end

    //R4, MLHU, MLHCU and the dot products multiply in EX and finish in MEM
    assign id_is_mul = is_r4 || is_dot || (is_r3 && (r3_op == 4'b1001 || r3_op == 4'b1010));
    assign id_rs1_late = is_r4 || is_dot;

    //nop, store, branch and halt do not write, and $0 is hardwired to 0 so a write to it is dropped
    assign id_dest_reg = id_instr[4:0];
    assign id_write_en = (is_old_op || is_dot || id_is_addi || id_is_load || id_is_rdcnt) && (id_dest_reg != 5'd0);

    reg_file u_rf(.clk(clk), .rst(rst),
        .rs1_addr(id_rs1_addr), .rs2_addr(id_rs2_addr), .rs3_addr(id_rs3_addr),
        .wr_en(wb_wr_en), .wr_addr(wb_wr_addr), .wr_data(wb_wr_data),
        .rs1_data(id_rs1_data), .rs2_data(id_rs2_data), .rs3_data(id_rs3_data),
        .rs1_byp(rf_rs1_byp), .rs2_byp(rf_rs2_byp), .rs3_byp(rf_rs3_byp));

    //a bypass only counts on a source the instruction actually reads
    assign id_rs1_byp = rf_rs1_byp && id_uses_rs1;
    assign id_rs2_byp = rf_rs2_byp && id_uses_rs2;
    assign id_rs3_byp = rf_rs3_byp && id_uses_rs3;
endmodule
