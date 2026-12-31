`timescale 1ns / 1ps

module id_stage_tb import isa_opcodes_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic [31:0] id_instr;
    logic id_valid;
    logic wb_wr_en;
    logic [4:0] wb_wr_addr;
    logic [127:0] wb_wr_data;
    logic [4:0] id_rs1_addr, id_rs2_addr, id_rs3_addr;
    logic id_uses_rs1, id_uses_rs2, id_uses_rs3;
    logic [127:0] id_rs1_data, id_rs2_data, id_rs3_data;
    logic id_rs1_byp, id_rs2_byp, id_rs3_byp;
    logic id_is_mul, id_rs1_late, id_write_en, id_halt;
    logic id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch;
    logic [14:0] id_imm;
    logic [8:0] flags;
    logic [4:0] id_dest_reg;

    id_stage dut (
        .clk(clk),
        .rst(rst),
        .id_instr(id_instr),
        .id_valid(id_valid),
        .wb_wr_en(wb_wr_en),
        .wb_wr_addr(wb_wr_addr),
        .wb_wr_data(wb_wr_data),
        .id_rs1_addr(id_rs1_addr),
        .id_rs2_addr(id_rs2_addr),
        .id_rs3_addr(id_rs3_addr),
        .id_uses_rs1(id_uses_rs1),
        .id_uses_rs2(id_uses_rs2),
        .id_uses_rs3(id_uses_rs3),
        .id_rs1_data(id_rs1_data),
        .id_rs2_data(id_rs2_data),
        .id_rs3_data(id_rs3_data),
        .id_rs1_byp(id_rs1_byp),
        .id_rs2_byp(id_rs2_byp),
        .id_rs3_byp(id_rs3_byp),
        .id_is_mul(id_is_mul),
        .id_rs1_late(id_rs1_late),
        .id_is_load(id_is_load),
        .id_is_store(id_is_store),
        .id_is_addi(id_is_addi),
        .id_is_rdcnt(id_is_rdcnt),
        .id_is_branch(id_is_branch),
        .id_imm(id_imm),
        .id_write_en(id_write_en),
        .id_dest_reg(id_dest_reg),
        .id_halt(id_halt)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //bypass values, chosen so they cannot be mistaken for a preload value
    localparam logic [127:0] W1 = 128'hAAAA_AAAA_AAAA_AAAA_AAAA_AAAA_AAAA_AAAA;
    localparam logic [127:0] W2 = 128'h5555_5555_5555_5555_5555_5555_5555_5555;
    localparam logic [127:0] W3 = 128'h1234_5678_9ABC_DEF0_0FED_CBA9_8765_4321;
    localparam logic [127:0] JUNK = 128'hBAD7_BAD6_BAD5_BAD4_BAD3_BAD2_BAD1_BAD0;

    //preload value of register n, n in every byte
    function automatic logic [127:0] val(input logic [4:0] n);
        return {16{3'b000, n}};
    endfunction

    //what a read port should return: the write data on a bypass, else the preload ($0 is 0)
    function automatic logic [127:0] port_data(input logic [4:0] a);
        if (wb_wr_en && (wb_wr_addr == a)) begin
            return wb_wr_data;
        end
        if (a == 5'd0) begin
            return '0;
        end
        return val(a);
    endfunction

    //apply inputs and check outputs against known
    task automatic check(
        input string name,
        input logic [31:0] instr,
        input logic valid, // id_valid
        input logic we, // wb_wr_en
        input logic [4:0] wa, // wb_wr_addr
        input logic [127:0] wd, // wb_wr_data
        input logic [4:0] exp_a1,
        input logic [4:0] exp_a2,
        input logic [4:0] exp_a3,
        input logic [2:0] exp_uses, // {rs1, rs2, rs3}
        input logic [2:0] exp_byp, // {rs1, rs2, rs3}
        input logic [8:0] exp_flags, // {is_mul, rs1_late, load, store, addi, rdcnt, branch, write_en, halt}
        input logic [14:0] exp_imm = 15'd0 // only checked if one of the 5 flags after rs1_late is on
    );
        logic [127:0] exp_d1, exp_d2, exp_d3;
        logic ok;

        id_instr = instr;
        id_valid = valid;
        wb_wr_en = we;
        wb_wr_addr = wa;
        wb_wr_data = wd;
        #10;//wait 10 between cases

        num_tests++;

        flags = {id_is_mul, id_rs1_late, id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch, id_write_en, id_halt};

        exp_d1 = port_data(exp_a1);
        exp_d2 = port_data(exp_a2);
        exp_d3 = port_data(exp_a3);

        //check if res is correct
        ok = (id_rs1_addr === exp_a1) &&
             (id_rs2_addr === exp_a2) &&
             (id_rs3_addr === exp_a3) &&
             ({id_uses_rs1, id_uses_rs2, id_uses_rs3} === exp_uses) &&
             (id_rs1_data === exp_d1) &&
             (id_rs2_data === exp_d2) &&
             (id_rs3_data === exp_d3) &&
             ({id_rs1_byp, id_rs2_byp, id_rs3_byp} === exp_byp) &&
             (flags === exp_flags) &&
             (exp_flags[6:2] == 5'd0 || id_imm === exp_imm) &&
             (id_dest_reg === instr[4:0]);

        if (ok) begin
            $display("PASS %-8s src=$%0d $%0d $%0d uses=%b byp=%b flags=%b", name, id_rs1_addr, id_rs2_addr, id_rs3_addr,
                     {id_uses_rs1, id_uses_rs2, id_uses_rs3}, {id_rs1_byp, id_rs2_byp, id_rs3_byp},
                     flags);
        end else begin
            num_errors++;
            $display("FAIL %-8s instr=%b valid=%b", name, instr, valid);
            $display("    wr_en=%b wr_addr=$%0d wr_data=%h", we, wa, wd);
            $display("    got src=$%0d $%0d $%0d uses=%b byp=%b", id_rs1_addr, id_rs2_addr, id_rs3_addr,
                     {id_uses_rs1, id_uses_rs2, id_uses_rs3}, {id_rs1_byp, id_rs2_byp, id_rs3_byp});
            $display("    exp src=$%0d $%0d $%0d uses=%b byp=%b", exp_a1, exp_a2, exp_a3, exp_uses, exp_byp);
            $display("    got flags=%b dest=$%0d imm=%h", flags, id_dest_reg, id_imm);
            $display("    exp flags=%b dest=$%0d imm=%h", exp_flags, instr[4:0], exp_imm);
            $display("    got data %h %h %h", id_rs1_data, id_rs2_data, id_rs3_data);
            $display("    exp data %h %h %h", exp_d1, exp_d2, exp_d3);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        rst = 1'b1;
        id_instr = '0;
        id_valid = 1'b0;
        wb_wr_en = 1'b0;
        wb_wr_addr = '0;
        wb_wr_data = '0;
        //32 reset edges, then preload $1 to $31 through the write port
        //testbench only so a loop is fine here
        repeat (32) begin
            #5;
            clk = 1'b1;
            #5;
            clk = 1'b0;
        end
        rst = 1'b0;
        for (int n = 1; n < 32; n++) begin
            wb_wr_en = 1'b1;
            wb_wr_addr = n[4:0];
            wb_wr_data = val(n[4:0]);
            #5;
            clk = 1'b1;
            #5;
            clk = 1'b0;
        end
        wb_wr_en = 1'b0;
        #1;

        //DECODE BY FORMAT

        // a) normal: LI $6, 3, 0x1234, rd goes on rs1, rs2 and rs3 are raw immediate bits
        check("FMT 1", {7'd0, 1'b0, 3'd3, 16'h1234, 5'd6}, 1'b1, 1'b0, 5'd0, '0,
            5'd6, 5'd17, 5'd4, 3'b100, 3'b000, 9'b00_00000_10);

        // b) normal: R4 SLMSHS $20, $9, $14, $27 reads all three sources
        check("FMT 2", {7'd0, 2'b10, 3'b111, 5'd27, 5'd14, 5'd9, 5'd20}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd14, 5'd27, 3'b111, 3'b000, 9'b11_00000_10);

        // c) edge: LI $13, 7, 0xFFFF, idx 7 sets bit 23 and it is still an LI
        // rs1 must be rd 13, not the 31 in bits 9:5
        check("FMT 3", {7'd0, 1'b0, 3'd7, 16'hFFFF, 5'd13}, 1'b1, 1'b0, 5'd0, '0,
            5'd13, 5'd31, 5'd31, 3'b100, 3'b000, 9'b00_00000_10);

        // d) edge: the all-zero instruction is LI $0, 0, 0, not a NOP, so it reads rs1 but $0 is never written
        check("FMT 4", {7'd0, 1'b0, 3'd0, 16'h0000, 5'd0}, 1'b1, 1'b0, 5'd0, '0,
            5'd0, 5'd0, 5'd0, 3'b100, 3'b000, 9'b00_00000_00);

        // e) edge: AND $5, $6, $7 with opcode bits 22:19 set decodes like a clean AND
        // only bits 18:15 pick the op, the rs3 slot is {1, 0101} = 21
        check("FMT 5", {7'd0, 2'b11, 4'b1111, 4'b0101, 5'd7, 5'd6, 5'd5}, 1'b1, 1'b0, 5'd0, '0,
            5'd6, 5'd7, 5'd21, 3'b110, 3'b000, 9'b00_00000_10);

        //R3 OPCODES

        //every opcode with rd $11, rs1 $9, rs2 $10, each row of the uses_rs2 case once
        //one-source ops keep a nonzero rs2 field so only the flag changes
        check("NOP", {7'd0, 2'b11, 4'b0000, 4'b0000, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd0, 3'b000, 3'b000, 9'b00_00000_00);
        check("ABSDB", {7'd0, 2'b11, 4'b0000, 4'b0001, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd1, 3'b110, 3'b000, 9'b00_00000_10);
        check("AU", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd2, 3'b110, 3'b000, 9'b00_00000_10);
        check("CNT1W", {7'd0, 2'b11, 4'b0000, 4'b0011, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd3, 3'b100, 3'b000, 9'b00_00000_10);
        check("AHS", {7'd0, 2'b11, 4'b0000, 4'b0100, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd4, 3'b110, 3'b000, 9'b00_00000_10);
        check("AND", {7'd0, 2'b11, 4'b0000, 4'b0101, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd5, 3'b110, 3'b000, 9'b00_00000_10);
        check("BCW", {7'd0, 2'b11, 4'b0000, 4'b0110, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd6, 3'b100, 3'b000, 9'b00_00000_10);
        check("MAXWS", {7'd0, 2'b11, 4'b0000, 4'b0111, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd7, 3'b110, 3'b000, 9'b00_00000_10);
        check("MINWS", {7'd0, 2'b11, 4'b0000, 4'b1000, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd8, 3'b110, 3'b000, 9'b00_00000_10);
        check("MLHU", {7'd0, 2'b11, 4'b0000, 4'b1001, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd9, 3'b110, 3'b000, 9'b10_00000_10);
        check("MLHCU", {7'd0, 2'b11, 4'b0000, 4'b1010, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd10, 3'b100, 3'b000, 9'b10_00000_10);
        check("OR", {7'd0, 2'b11, 4'b0000, 4'b1011, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd11, 3'b110, 3'b000, 9'b00_00000_10);
        check("CNTLZ", {7'd0, 2'b11, 4'b0000, 4'b1100, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd12, 3'b100, 3'b000, 9'b00_00000_10);
        check("ROTW", {7'd0, 2'b11, 4'b0000, 4'b1101, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd13, 3'b110, 3'b000, 9'b00_00000_10);
        check("SFWU", {7'd0, 2'b11, 4'b0000, 4'b1110, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd14, 3'b110, 3'b000, 9'b00_00000_10);
        check("SFHS", {7'd0, 2'b11, 4'b0000, 4'b1111, 5'd10, 5'd9, 5'd11}, 1'b1, 1'b0, 5'd0, '0,
            5'd9, 5'd10, 5'd15, 3'b110, 3'b000, 9'b00_00000_10);

        //BYPASS FLAGS

        // a) normal: LI $13, 0, 1 while WB writes $13, LI gets the new old value
        check("BYP 1", {7'd0, 1'b0, 3'd0, 16'h0001, 5'd13}, 1'b1, 1'b1, 5'd13, W2,
            5'd13, 5'd0, 5'd0, 3'b100, 3'b100, 9'b00_00000_10);

        // b) edge: AU $7, $2, $5 while WB writes $2, the unused rs3 slot (2) also matches
        // the rs3 flag stays 0 but its data is still bypassed, only the flag is gated
        check("BYP 2", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd5, 5'd2, 5'd7}, 1'b1, 1'b1, 5'd2, W1,
            5'd2, 5'd5, 5'd2, 3'b110, 3'b100, 9'b00_00000_10);

        // c) edge: SIMALS $1, $20, $20, $20 while WB writes $20, all three ports hit
        check("BYP 3", {7'd0, 2'b10, 3'b000, 5'd20, 5'd20, 5'd20, 5'd1}, 1'b1, 1'b1, 5'd20, W3,
            5'd20, 5'd20, 5'd20, 3'b111, 3'b111, 9'b11_00000_10);

        // d) edge: the same with wr_en 0, stored value and no flags
        check("BYP 4", {7'd0, 2'b10, 3'b000, 5'd20, 5'd20, 5'd20, 5'd1}, 1'b1, 1'b0, 5'd20, JUNK,
            5'd20, 5'd20, 5'd20, 3'b111, 3'b000, 9'b11_00000_10);

        //WRITE ENABLE

        // a) edge: AU $16, $1, $2, dest 16 = 10000 so a check on only the low bits would block it
        check("WE 1", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd16}, 1'b1, 1'b0, 5'd0, '0,
            5'd1, 5'd2, 5'd2, 3'b110, 3'b000, 9'b00_00000_10);

        // b) edge: AU $0, $1, $2 still reads its sources but does not write
        check("WE 2", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd0}, 1'b1, 1'b0, 5'd0, '0,
            5'd1, 5'd2, 5'd2, 3'b110, 3'b000, 9'b00_00000_00);

        //HALT AND BUBBLES

        // a) normal: HALT uses nothing and writes nothing
        check("HALT 1", HALT_INSTR, 1'b1, 1'b0, 5'd0, '0,
            5'd0, 5'd0, 5'd0, 3'b000, 3'b000, 9'b00_00000_01);

        // b) edge: SIMALS $1, $20, $20, $20 in a bubble while WB writes $20, every flag is off
        check("BUB 1", {7'd0, 2'b10, 3'b000, 5'd20, 5'd20, 5'd20, 5'd1}, 1'b0, 1'b1, 5'd20, W3,
            5'd20, 5'd20, 5'd20, 3'b000, 3'b000, 9'b00_00000_00);

        // c) edge: HALT in a bubble does not stop anything
        check("BUB 2", HALT_INSTR, 1'b0, 1'b0, 5'd0, '0,
            5'd0, 5'd0, 5'd0, 3'b000, 3'b000, 9'b00_00000_00);

        //ADDI AND RDCNT

        // a) normal: ADDI $9, $7, 5, the 5 lands in the rs2 field and is not a register
        check("ADDI 1", {OP_ADDI, 15'd5, 5'd7, 5'd9}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd5, 5'd0, 3'b100, 3'b000, 9'b00_00100_10, 15'd5);

        // b) edge: ADDI $9, $7, -1, every immediate bit is 1
        check("ADDI 2", {OP_ADDI, 15'h7FFF, 5'd7, 5'd9}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd31, 5'd31, 3'b100, 3'b000, 9'b00_00100_10, 15'h7FFF);

        // c) edge: ADDI $0, $7, 5 does not write
        check("ADDI 3", {OP_ADDI, 15'd5, 5'd7, 5'd0}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd5, 5'd0, 3'b100, 3'b000, 9'b00_00100_00, 15'd5);

        // d) normal: RDCNT $9, 3 reads no register at all
        check("RDCNT 1", {OP_RDCNT, 15'd3, 5'd0, 5'd9}, 1'b1, 1'b0, 5'd0, '0,
            5'd0, 5'd3, 5'd0, 3'b000, 3'b000, 9'b00_00010_10, 15'd3);

        //LOAD

        // a) normal: LD $9, 5($7)
        check("LD 1", {OP_LD, 15'd5, 5'd7, 5'd9}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd5, 5'd0, 3'b100, 3'b000, 9'b00_10000_10, 15'd5);

        // b) edge: the base $7 is being written by WB, so it comes from the bypass
        check("LD 2", {OP_LD, 15'd5, 5'd7, 5'd9}, 1'b1, 1'b1, 5'd7, W3,
            5'd7, 5'd5, 5'd0, 3'b100, 3'b100, 9'b00_10000_10, 15'd5);

        // c) edge: a load in a bubble does nothing
        check("LD 3", {OP_LD, 15'd5, 5'd7, 5'd9}, 1'b0, 1'b0, 5'd0, '0,
            5'd7, 5'd5, 5'd0, 3'b000, 3'b000, 9'b00_00000_00, 15'd0);

        //STORE

        // a) normal: ST $20, 5($7) reads both, and the 5 in the rd field is not a dest
        check("ST 1", {OP_ST, 10'd0, 5'd20, 5'd7, 5'd5}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd0, 3'b110, 3'b000, 9'b00_01000_00, 15'd5);

        // b) edge: every part of the split immediate is different
        // high bits 10101_01010, low bits 11001
        check("ST 2", {OP_ST, 10'b10101_01010, 5'd20, 5'd7, 5'b11001}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd10, 3'b110, 3'b000, 9'b00_01000_00, 15'b10101_01010_11001);

        // c) edge: the value to store is being written by WB, so it comes from the bypass
        check("ST 3", {OP_ST, 10'd0, 5'd20, 5'd7, 5'd5}, 1'b1, 1'b1, 5'd20, W3,
            5'd7, 5'd20, 5'd0, 3'b110, 3'b010, 9'b00_01000_00, 15'd5);

        // d) edge: a store in a bubble must not write memory
        check("ST 4", {OP_ST, 10'd0, 5'd20, 5'd7, 5'd5}, 1'b0, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd0, 3'b000, 3'b000, 9'b00_00000_00, 15'd0);

        //BRANCH

        // a) normal: BEQ $7, $20, 5 reads both, and the 5 in the rd field is not a dest
        check("BEQ", {OP_BEQ, 10'd0, 5'd20, 5'd7, 5'd5}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd0, 3'b110, 3'b000, 9'b00_00001_00, 15'd5);

        // b) normal: BNE $7, $20, -3, backwards like the end of a loop
        check("BNE", {OP_BNE, 10'h3FF, 5'd20, 5'd7, 5'b11101}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd31, 3'b110, 3'b000, 9'b00_00001_00, 15'h7FFD);

        // c) edge: BLT $20, $20 while WB writes $20, both sides of the compare come from the bypass
        check("BLT", {OP_BLT, 10'd0, 5'd20, 5'd20, 5'd5}, 1'b1, 1'b1, 5'd20, W3,
            5'd20, 5'd20, 5'd0, 3'b110, 3'b110, 9'b00_00001_00, 15'd5);

        // d) edge: every part of the split offset is different
        // high bits 10101_01010, low bits 11001
        check("BGE", {OP_BGE, 10'b10101_01010, 5'd20, 5'd7, 5'b11001}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd10, 3'b110, 3'b000, 9'b00_00001_00, 15'b10101_01010_11001);

        // e) edge: a branch in a bubble must not redirect fetch
        check("BR BUB", {OP_BEQ, 10'd0, 5'd20, 5'd7, 5'd5}, 1'b0, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd0, 3'b000, 3'b000, 9'b00_00000_00, 15'd0);

        //DOT PRODUCTS

        // a) normal: DP4S $5, $7, $20, $8 reads all three, rs1 is the accumulator so it is late
        check("DP4S 1", {OP_DP4S, 5'd0, 5'd8, 5'd20, 5'd7, 5'd5}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd8, 3'b111, 3'b000, 9'b11_00000_10);

        // b) edge: DP4SB $5, $20, $20, $20, 3 while WB writes $20, all three come from the bypass
        check("DP4SB 1", {OP_DP4SB, 5'd3, 5'd20, 5'd20, 5'd20, 5'd5}, 1'b1, 1'b1, 5'd20, W3,
            5'd20, 5'd20, 5'd20, 3'b111, 3'b111, 9'b11_00000_10);

        // c) edge: DP4SB $0 still reads its sources but does not write
        check("DP4SB 2", {OP_DP4SB, 5'd1, 5'd8, 5'd20, 5'd7, 5'd0}, 1'b1, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd8, 3'b111, 3'b000, 9'b11_00000_00);

        // d) edge: in a bubble it does nothing
        check("DP4S 2", {OP_DP4S, 5'd0, 5'd8, 5'd20, 5'd7, 5'd5}, 1'b0, 1'b0, 5'd0, '0,
            5'd7, 5'd20, 5'd8, 3'b000, 3'b000, 9'b00_00000_00);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
