`timescale 1ns / 1ps

//forwarding muxes in front of the split ALU
//ID already decided which value each src takes, at most one select per src is on
//one adder does load addresses, store addresses and ADDI
//branches are decided here, if the prediction was wrong redirect goes straight back to fetch
module ex_stage import core_params_pkg::*;(
    input logic [31:0] ex_instr,
    input logic [PC_W-1:0] ex_pc,
    input logic [127:0] ex_rs1_data, ex_rs2_data, ex_rs3_data,
    input logic ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem,
    input logic ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb,
    input logic [127:0] mem_alu_result,
    input logic [127:0] wb_result,
    input logic ex_is_load, ex_is_addi, ex_is_rdcnt, ex_is_branch,
    input logic ex_pred, // fetch went to the branch target
    input logic [14:0] ex_imm,
    input logic mem_is_store,
    input logic [DADDR_W-1:0] mem_addr,
    input logic [31:0] cycles, retired, stalls, branches, mispredicts,
    output logic ex_taken, // what the branch really does
    output logic [PC_W-1:0] ex_target,
    output logic redirect, // wrong prediction
    output logic [PC_W-1:0] redirect_pc,
    output logic [127:0] ex_alu_result, // anything that finishes in EX
    output logic [DADDR_W-1:0] ex_addr,
    output logic [127:0] ex_store_line,
    output logic ex_fwd_line, // load right behind a store to the same line
    output logic [127:0] ex_acc, // rs1 for the add in MEM
    output logic [127:0] ex_prod_int, ex_prod_outer,
    output logic [135:0] ex_prod_mid,
    output logic [255:0] ex_prod_dot
);
    logic [127:0] ex_rs1, ex_rs2, ex_rs3;
    logic [31:0] sum, count;
    logic equal, less;

    assign ex_rs1 = ex_fwd_rs1_mem ? mem_alu_result : (ex_fwd_rs1_wb ? wb_result : ex_rs1_data);
    assign ex_rs2 = ex_fwd_rs2_mem ? mem_alu_result : (ex_fwd_rs2_wb ? wb_result : ex_rs2_data);
    assign ex_rs3 = ex_fwd_rs3_mem ? mem_alu_result : (ex_fwd_rs3_wb ? wb_result : ex_rs3_data);
    assign ex_acc = ex_rs1;
    assign ex_store_line = ex_rs2;

    //word 0 of rs1 plus the immediate, addresses past the end of the memory wrap
    assign sum = ex_rs1[31:0] + {{17{ex_imm[14]}}, ex_imm};
    assign ex_addr = sum[DADDR_W-1:0];

    //the store writes on the same edge this load reads, so the load would get the old line
    assign ex_fwd_line = ex_is_load && mem_is_store && (mem_addr == ex_addr);

    //branches compare word 0, signed
    //BEQ BNE BLT BGE, bit 26 picks which compare and bit 25 flips it
    assign equal = ex_rs1[31:0] == ex_rs2[31:0];
    assign less = $signed(ex_rs1[31:0]) < $signed(ex_rs2[31:0]);
    assign ex_taken = (ex_instr[26] ? less : equal) ^ ex_instr[25];
    assign ex_target = ex_pc + ex_imm[PC_W-1:0];

    //wrong in either direction, a branch that was predicted taken goes on with the next slot instead
    assign redirect = ex_is_branch && (ex_taken ^ ex_pred);
    assign redirect_pc = ex_pred ? ex_pc + 1'b1 : ex_target;

    //RDCNT, the immediate picks the counter
    always_comb begin
        case (ex_imm[2:0])
            3'd0: count = cycles;
            3'd1: count = retired;
            3'd2: count = stalls;
            3'd3: count = branches;
            default: count = mispredicts;
        endcase
    end

    ex_alu u_alu (
        .instruction(ex_instr[24:0]),
        .rs1(ex_rs1), .rs2(ex_rs2),
        .use_scalar(ex_is_addi || ex_is_rdcnt), .scalar(ex_is_addi ? sum : count),
        .rd(ex_alu_result)
    );

    mul_unit u_mul (
        .instruction(ex_instr[24:0]),
        .rs1(ex_rs1), .rs2(ex_rs2), .rs3(ex_rs3),
        .prod_int(ex_prod_int), .prod_outer(ex_prod_outer), .prod_mid(ex_prod_mid)
    );

    //DP4S is opcode 8 and DP4SB is 9
    dot_unit u_dot (
        .broadcast(ex_instr[25]), .idx(ex_instr[21:20]),
        .rs2(ex_rs2), .rs3(ex_rs3),
        .prod_dot(ex_prod_dot)
    );
endmodule
