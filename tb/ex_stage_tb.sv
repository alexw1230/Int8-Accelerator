`timescale 1ns / 1ps

module ex_stage_tb import core_params_pkg::*, isa_opcodes_pkg::*;;

    // DUT signals
    logic [31:0] ex_instr;
    logic [PC_W-1:0] ex_pc;
    logic [127:0] ex_rs1_data, ex_rs2_data, ex_rs3_data;
    logic ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem;
    logic ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb;
    logic [127:0] mem_alu_result;
    logic [127:0] wb_result;
    logic ex_is_load, ex_is_addi, ex_is_rdcnt, ex_is_branch;
    logic [14:0] ex_imm;
    logic mem_is_store;
    logic [DADDR_W-1:0] mem_addr;
    logic [31:0] cycles, retired, stalls, branches, mispredicts;
    logic ex_pred, ex_taken;
    logic [PC_W-1:0] ex_target;
    logic redirect;
    logic [PC_W-1:0] redirect_pc;
    logic [127:0] ex_alu_result;
    logic [DADDR_W-1:0] ex_addr;
    logic [127:0] ex_store_line;
    logic ex_fwd_line;
    logic [127:0] ex_acc;
    logic [127:0] ex_prod_int, ex_prod_outer;
    logic [135:0] ex_prod_mid;
    logic [255:0] ex_prod_dot;

    ex_stage dut (
        .ex_instr(ex_instr),
        .ex_pc(ex_pc),
        .ex_rs1_data(ex_rs1_data),
        .ex_rs2_data(ex_rs2_data),
        .ex_rs3_data(ex_rs3_data),
        .ex_fwd_rs1_mem(ex_fwd_rs1_mem),
        .ex_fwd_rs2_mem(ex_fwd_rs2_mem),
        .ex_fwd_rs3_mem(ex_fwd_rs3_mem),
        .ex_fwd_rs1_wb(ex_fwd_rs1_wb),
        .ex_fwd_rs2_wb(ex_fwd_rs2_wb),
        .ex_fwd_rs3_wb(ex_fwd_rs3_wb),
        .mem_alu_result(mem_alu_result),
        .wb_result(wb_result),
        .ex_is_load(ex_is_load),
        .ex_is_addi(ex_is_addi),
        .ex_is_rdcnt(ex_is_rdcnt),
        .ex_is_branch(ex_is_branch),
        .ex_pred(ex_pred),
        .ex_imm(ex_imm),
        .mem_is_store(mem_is_store),
        .mem_addr(mem_addr),
        .cycles(cycles),
        .retired(retired),
        .stalls(stalls),
        .branches(branches),
        .mispredicts(mispredicts),
        .ex_taken(ex_taken),
        .ex_target(ex_target),
        .redirect(redirect),
        .redirect_pc(redirect_pc),
        .ex_alu_result(ex_alu_result),
        .ex_addr(ex_addr),
        .ex_store_line(ex_store_line),
        .ex_fwd_line(ex_fwd_line),
        .ex_acc(ex_acc),
        .ex_prod_int(ex_prod_int),
        .ex_prod_outer(ex_prod_outer),
        .ex_prod_mid(ex_prod_mid),
        .ex_prod_dot(ex_prod_dot)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //ID/EX, MEM and WB values, the same in every word
    localparam logic [127:0] D1 = {4{32'd10}};
    localparam logic [127:0] D2 = {4{32'd2}};
    localparam logic [127:0] D3 = {4{32'd3}};
    localparam logic [127:0] M = {4{32'd20}};
    localparam logic [127:0] W = {4{32'h0002_0005}}; // low half 5, bit 17 set so the long multiply uses mid

    //what to compare, a multiply leaves the ALU result unused and the other way around
    localparam logic [1:0] ALU = 2'd0;
    localparam logic [1:0] INT = 2'd1;
    localparam logic [1:0] LONG = 2'd2;

    //apply inputs and check outputs against known
    task automatic check(
        input string name,
        input logic [24:0] instr,
        input logic [2:0] mem, // {rs1, rs2, rs3} from MEM
        input logic [2:0] wb, // {rs1, rs2, rs3} from WB
        input logic [1:0] kind,
        input logic [127:0] exp_acc, // rs1 after the mux
        input logic [127:0] exp_res, // ALU result, int products or outer
        input logic [135:0] exp_mid // LONG only
    );
        logic [127:0] got;
        logic ok;

        ex_instr = {7'd0, instr};
        {ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem} = mem;
        {ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb} = wb;
        #10;//wait 10 between cases

        num_tests++;

        got = (kind == ALU) ? ex_alu_result : ((kind == INT) ? ex_prod_int : ex_prod_outer);

        //check if res is correct
        ok = (ex_acc === exp_acc) &&
             (got === exp_res) &&
             (kind != LONG || ex_prod_mid === exp_mid);

        if (ok) begin
            $display("PASS %-8s mem=%b wb=%b res=%h", name, mem, wb, got);
        end else begin
            num_errors++;
            $display("FAIL %-8s instr=%h mem=%b wb=%b", name, instr, mem, wb);
            $display("    got rs1=%h res=%h mid=%h", ex_acc, got, ex_prod_mid);
            $display("    exp rs1=%h res=%h mid=%h", exp_acc, exp_res, exp_mid);
        end
    endtask

    //the same for the instructions with an immediate
    task automatic check_imm(
        input string name,
        input logic [31:0] instr,
        input logic [2:0] kind, // {load, addi, rdcnt}, all 0 is a store
        input logic [14:0] imm,
        input logic [1:0] mem, // {rs1, rs2} from MEM
        input logic [1:0] wb, // {rs1, rs2} from WB
        input logic store, // mem_is_store
        input logic [9:0] store_addr, // mem_addr
        input logic [127:0] exp_res, // ADDI and RDCNT only
        input logic [9:0] exp_addr, // not for RDCNT
        input logic exp_line // ex_fwd_line
    );
        logic [127:0] exp_store;
        logic ok;

        ex_instr = instr;
        {ex_is_load, ex_is_addi, ex_is_rdcnt} = kind;
        ex_imm = imm;
        {ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem} = {mem, 1'b0};
        {ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb} = {wb, 1'b0};
        mem_is_store = store;
        mem_addr = store_addr;
        #10;//wait 10 between cases

        num_tests++;

        exp_store = mem[0] ? M : (wb[0] ? W : D2);

        //check if res is correct
        ok = (ex_store_line === exp_store) &&
             (ex_fwd_line === exp_line) &&
             (kind[0] || ex_addr === exp_addr) &&
             (kind[1:0] == 2'd0 || ex_alu_result === exp_res);

        if (ok) begin
            $display("PASS %-8s addr=%0d res=%h store=%h line=%b", name, ex_addr, ex_alu_result, ex_store_line, ex_fwd_line);
        end else begin
            num_errors++;
            $display("FAIL %-8s instr=%h kind=%b imm=%h mem=%b wb=%b store=%b to %0d", name, instr, kind, imm, mem, wb, store, store_addr);
            $display("    got addr=%0d res=%h store=%h line=%b", ex_addr, ex_alu_result, ex_store_line, ex_fwd_line);
            $display("    exp addr=%0d res=%h store=%h line=%b", exp_addr, exp_res, exp_store, exp_line);
        end
    endtask

    //and for branches, words 1 to 3 of the two registers are always different
    task automatic check_br(
        input string name,
        input logic [6:0] op,
        input logic is_branch,
        input logic [31:0] a, // rs1 word 0 from ID/EX
        input logic [31:0] b, // rs2 word 0 from ID/EX
        input logic [1:0] mem, // {rs1, rs2} from MEM
        input logic [1:0] wb, // {rs1, rs2} from WB
        input logic [9:0] pc,
        input logic [14:0] offset,
        input logic exp_taken,
        input logic [9:0] exp_target, // only if taken
        input logic pred = 1'b0 // ex_pred
    );
        logic exp_redirect;
        logic [9:0] exp_pc;
        logic ok;

        ex_instr = {op, offset[14:5], 5'd2, 5'd1, offset[4:0]};
        {ex_is_load, ex_is_addi, ex_is_rdcnt, ex_is_branch} = {3'b000, is_branch};
        ex_rs1_data = {96'd0, a};
        ex_rs2_data = {{96{1'b1}}, b};
        {ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem} = {mem, 1'b0};
        {ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb} = {wb, 1'b0};
        ex_pred = pred;
        ex_pc = pc;
        ex_imm = offset;
        #10;//wait 10 between cases

        num_tests++;

        //check if res is correct
        //a right guess does nothing, a wrong one goes to the target or to the slot behind the branch
        exp_redirect = is_branch && (exp_taken != pred);
        exp_pc = pred ? pc + 10'd1 : exp_target;
        ok = (redirect === exp_redirect) &&
             (!exp_redirect || redirect_pc === exp_pc) &&
             (!is_branch || ex_taken === exp_taken) &&
             (!is_branch || !exp_taken || ex_target === exp_target);

        if (ok) begin
            $display("PASS %-8s pred=%b taken=%b target=%0d redirect=%b to %0d", name, pred, ex_taken, ex_target, redirect, redirect_pc);
        end else begin
            num_errors++;
            $display("FAIL %-8s op=%h rs1=%h rs2=%h mem=%b wb=%b pc=%0d offset=%0d pred=%b", name, op, a, b, mem, wb, pc, $signed(offset), pred);
            $display("    got taken=%b target=%0d redirect=%b to %0d", ex_taken, ex_target, redirect, redirect_pc);
            $display("    exp taken=%b target=%0d redirect=%b to %0d", exp_taken, exp_target, exp_redirect, exp_pc);
        end
    endtask

    //and for the dot products, every byte of rs2 is 2 and word n of rs3 has n + 1 in every byte
    task automatic check_dot(
        input string name,
        input logic [6:0] op,
        input logic [1:0] idx,
        input logic [1:0] mem, // {rs2, rs3} from MEM
        input logic [1:0] wb, // {rs2, rs3} from WB
        input logic [255:0] exp // 4 products for each word
    );
        ex_instr = {op, 3'd0, idx, 5'd3, 5'd2, 5'd1, 5'd4};
        {ex_is_load, ex_is_addi, ex_is_rdcnt, ex_is_branch} = 4'b0000;
        ex_rs2_data = {16{8'd2}};
        ex_rs3_data = {{4{8'd4}}, {4{8'd3}}, {4{8'd2}}, {4{8'd1}}};
        {ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem} = {1'b0, mem};
        {ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb} = {1'b0, wb};
        #10;//wait 10 between cases

        num_tests++;

        //check if res is correct
        if (ex_prod_dot === exp) begin
            $display("PASS %-8s products=%h", name, ex_prod_dot);
        end else begin
            num_errors++;
            $display("FAIL %-8s op=%h idx=%0d mem=%b wb=%b", name, op, idx, mem, wb);
            $display("    got %h", ex_prod_dot);
            $display("    exp %h", exp);
        end
    endtask

    // Test cases
    initial begin
        ex_rs1_data = D1;
        ex_rs2_data = D2;
        ex_rs3_data = D3;
        mem_alu_result = M;
        wb_result = W;
        {ex_is_load, ex_is_addi, ex_is_rdcnt, ex_is_branch} = 4'b0000;
        ex_pred = 1'b0;
        ex_pc = '0;
        ex_imm = '0;
        mem_is_store = 1'b0;
        mem_addr = '0;
        cycles = 32'h1111_1111;
        retired = 32'h2222_2222;
        stalls = 32'h3333_3333;
        branches = 32'h4444_4444;
        mispredicts = 32'h5555_5555;
        #1;

        //FORWARDING MUXES

        //SIMALS $4, $1, $2, $3, each product is rs3.lo * rs2.lo and rs1 goes on to MEM
        //ID/EX gives 10, 2, 3, MEM gives 20 and WB gives 5, so every select has its own product

        // a) normal: no forwarding, 3*2 = 6
        check("FWD 1", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b000, INT,
            D1, {4{32'd6}}, '0);

        // b) normal: rs1 from MEM, the products do not change
        check("FWD 2", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, INT,
            M, {4{32'd6}}, '0);

        // c) normal: rs1 from WB
        check("FWD 3", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b100, INT,
            W, {4{32'd6}}, '0);

        // d) edge: rs2 alone from MEM, 3*20 = 60, a select on the wrong mux shows here
        check("FWD 4", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b010, 3'b000, INT,
            D1, {4{32'd60}}, '0);

        // e) edge: rs2 alone from WB, 3*5 = 15
        check("FWD 5", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b010, INT,
            D1, {4{32'd15}}, '0);

        // f) edge: rs3 alone from MEM, 20*2 = 40
        check("FWD 6", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b001, 3'b000, INT,
            D1, {4{32'd40}}, '0);

        // g) edge: rs3 alone from WB, 5*2 = 10
        check("FWD 7", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b001, INT,
            D1, {4{32'd10}}, '0);

        // h) edge: all three at once from both places, 5*20 = 100
        check("FWD 8", {2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b010, 3'b101, INT,
            W, {4{32'd100}}, '0);

        //RESULTS

        // a) normal: AU $4, $1, $2 goes through ex_alu, 10 + 2 = 12
        check("RES 1", {2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b000, ALU,
            D1, {4{32'd12}}, '0);

        // b) normal: AU with rs1 from MEM and rs2 from WB, 20 + 2_0005 = 2_0019
        check("RES 2", {2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b010, ALU,
            M, {4{32'h0002_0019}}, '0);

        // c) edge: SLMALS with rs2 from WB, 3 * 2_0005 comes out in three pieces
        // outer = 3*5 = 15, high*low = 0*5 = 0, low*high = 3*1 = 3 since bit 17 counts as 1 in the high half
        check("RES 3", {2'b10, 3'b100, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b010, LONG,
            D1, {2{64'd15}}, {2{34'd3, 34'd0}});

        // d) edge: MLHU multiplies rs1, so its forward has to reach the multipliers too, 20*5 = 100
        check("RES 4", {2'b11, 4'b0000, 4'b1001, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b010, INT,
            M, {4{32'd100}}, '0);

        //ADDI

        // a) normal: ADDI $4, $1, 5, 10 + 5 = 15 and words 1 to 3 are cleared
        check_imm("ADDI 1", {OP_ADDI, 15'd5, 5'd1, 5'd4}, 3'b010, 15'd5, 2'b00, 2'b00, 1'b0, 10'd0,
            128'd15, 10'd15, 1'b0);

        // b) edge: 10 - 11 = -1, the sign does not spread into word 1
        check_imm("ADDI 2", {OP_ADDI, 15'h7FF5, 5'd1, 5'd4}, 3'b010, 15'h7FF5, 2'b00, 2'b00, 1'b0, 10'd0,
            128'hFFFF_FFFF, 10'd1023, 1'b0);

        // c) normal: rs1 from MEM, 20 + 5 = 25
        check_imm("ADDI 3", {OP_ADDI, 15'd5, 5'd1, 5'd4}, 3'b010, 15'd5, 2'b10, 2'b00, 1'b0, 10'd0,
            128'd25, 10'd25, 1'b0);

        // d) edge: this immediate puts the MAXWS opcode in the old bits, it must still add
        // 10 - 7968 = -7958 = FFFF_E0EA
        check_imm("ADDI 4", {OP_ADDI, 15'b11_0000_0111_00000, 5'd1, 5'd4}, 3'b010, 15'b11_0000_0111_00000, 2'b00, 2'b00, 1'b0, 10'd0,
            128'hFFFF_E0EA, 10'd234, 1'b0);

        //LOAD AND STORE ADDRESSES

        // a) normal: LD $4, 5($1), 10 + 5 = 15
        check_imm("LD 1", {OP_LD, 15'd5, 5'd1, 5'd4}, 3'b100, 15'd5, 2'b00, 2'b00, 1'b0, 10'd0,
            '0, 10'd15, 1'b0);

        // b) normal: LD $4, -3($1), 10 - 3 = 7
        check_imm("LD 2", {OP_LD, 15'h7FFD, 5'd1, 5'd4}, 3'b100, 15'h7FFD, 2'b00, 2'b00, 1'b0, 10'd0,
            '0, 10'd7, 1'b0);

        // c) edge: base 2_0005 from WB, only the low 10 bits are used
        check_imm("LD 3", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b100, 15'd0, 2'b00, 2'b10, 1'b0, 10'd0,
            '0, 10'd5, 1'b0);

        // d) normal: ST $2, 5($1), the line to store is rs2
        check_imm("ST 1", {OP_ST, 10'd0, 5'd2, 5'd1, 5'd5}, 3'b000, 15'd5, 2'b00, 2'b00, 1'b0, 10'd0,
            '0, 10'd15, 1'b0);

        // e) edge: base from WB and line from MEM at once
        check_imm("ST 2", {OP_ST, 10'd0, 5'd2, 5'd1, 5'd1}, 3'b000, 15'd1, 2'b01, 2'b10, 1'b0, 10'd0,
            '0, 10'd6, 1'b0);

        //LOAD RIGHT BEHIND A STORE

        // a) normal: both use line 15
        check_imm("LINE 1", {OP_LD, 15'd5, 5'd1, 5'd4}, 3'b100, 15'd5, 2'b00, 2'b00, 1'b1, 10'd15,
            '0, 10'd15, 1'b1);

        // b) edge: line 527 is only different in the top bit
        check_imm("LINE 2", {OP_LD, 15'd5, 5'd1, 5'd4}, 3'b100, 15'd5, 2'b00, 2'b00, 1'b1, 10'd527,
            '0, 10'd15, 1'b0);

        // c) edge: same address but it is not a store in MEM
        check_imm("LINE 3", {OP_LD, 15'd5, 5'd1, 5'd4}, 3'b100, 15'd5, 2'b00, 2'b00, 1'b0, 10'd15,
            '0, 10'd15, 1'b0);

        // d) edge: a store behind a store is not a load
        check_imm("LINE 4", {OP_ST, 10'd0, 5'd2, 5'd1, 5'd5}, 3'b000, 15'd5, 2'b00, 2'b00, 1'b1, 10'd15,
            '0, 10'd15, 1'b0);

        //RDCNT

        // a) normal: counter 0 is cycles
        check_imm("CNT 0", {OP_RDCNT, 15'd0, 5'd1, 5'd4}, 3'b001, 15'd0, 2'b00, 2'b00, 1'b0, 10'd0,
            128'h1111_1111, 10'd0, 1'b0);

        // b) normal: counter 1 is retired
        check_imm("CNT 1", {OP_RDCNT, 15'd1, 5'd1, 5'd4}, 3'b001, 15'd1, 2'b00, 2'b00, 1'b0, 10'd0,
            128'h2222_2222, 10'd0, 1'b0);

        // c) normal: counter 2 is stalls
        check_imm("CNT 2", {OP_RDCNT, 15'd2, 5'd1, 5'd4}, 3'b001, 15'd2, 2'b00, 2'b00, 1'b0, 10'd0,
            128'h3333_3333, 10'd0, 1'b0);

        // d) normal: counter 3 is branches
        check_imm("CNT 3", {OP_RDCNT, 15'd3, 5'd1, 5'd4}, 3'b001, 15'd3, 2'b00, 2'b00, 1'b0, 10'd0,
            128'h4444_4444, 10'd0, 1'b0);

        // e) normal: counter 4 is mispredicts
        check_imm("CNT 4", {OP_RDCNT, 15'd4, 5'd1, 5'd4}, 3'b001, 15'd4, 2'b00, 2'b00, 1'b0, 10'd0,
            128'h5555_5555, 10'd0, 1'b0);

        //BRANCH COMPARES, from slot 100 by +5

        // a) normal: BEQ with equal words, the other three words are different and do not count
        check_br("BEQ 1", OP_BEQ, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);

        // b) edge: BEQ where only the top bit is different
        check_br("BEQ 2", OP_BEQ, 1'b1, 32'd7, 32'h8000_0007, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        // c) normal: BNE is the opposite
        check_br("BNE 1", OP_BNE, 1'b1, 32'd7, 32'h8000_0007, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);
        check_br("BNE 2", OP_BNE, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        // d) normal: BLT, 3 < 7 but not the other way around
        check_br("BLT 1", OP_BLT, 1'b1, 32'd3, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);
        check_br("BLT 2", OP_BLT, 1'b1, 32'd7, 32'd3, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        // e) edge: BLT, equal is not less
        check_br("BLT 3", OP_BLT, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        // f) edge: BLT, -1 < 1, an unsigned compare gets this wrong
        check_br("BLT 4", OP_BLT, 1'b1, 32'hFFFF_FFFF, 32'd1, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);

        // g) edge: BLT, the most negative and the most positive, looking at the sign of a - b gets this wrong
        check_br("BLT 5", OP_BLT, 1'b1, 32'h8000_0000, 32'h7FFF_FFFF, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);

        // h) normal: BGE, greater and not greater
        check_br("BGE 1", OP_BGE, 1'b1, 32'd7, 32'd3, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);
        check_br("BGE 2", OP_BGE, 1'b1, 32'hFFFF_FFFF, 32'd1, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        // i) edge: BGE, equal counts
        check_br("BGE 3", OP_BGE, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);

        //BRANCH FORWARDING, MEM holds 20 and WB holds 2_0005

        // a) normal: rs1 from MEM, like a loop counter from the ADDI right ahead
        check_br("BFWD 1", OP_BEQ, 1'b1, 32'd0, 32'd20, 2'b10, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105);

        // b) normal: rs2 from WB
        check_br("BFWD 2", OP_BEQ, 1'b1, 32'h0002_0005, 32'd0, 2'b00, 2'b01, 10'd100, 15'd5, 1'b1, 10'd105);

        // c) edge: both forwarded, the values from ID/EX are equal but the new ones are not
        check_br("BFWD 3", OP_BEQ, 1'b1, 32'd7, 32'd7, 2'b01, 2'b10, 10'd100, 15'd5, 1'b0, 10'd0);

        //BRANCH TARGETS

        // a) normal: 100 - 3 = 97
        check_br("TGT 1", OP_BEQ, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'h7FFD, 1'b1, 10'd97);

        // b) edge: every bit of the pc and the offset counts, 341 + 682 = 1023
        check_br("TGT 2", OP_BEQ, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd341, 15'd682, 1'b1, 10'd1023);

        //PREDICTED TAKEN, everything above was predicted not taken

        // a) normal: it is taken, so fetch is already there and nothing happens
        check_br("PRED 1", OP_BEQ, 1'b1, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b1, 10'd105, 1'b1);

        // b) normal: it is not taken, fetch goes back to slot 101
        check_br("PRED 2", OP_BEQ, 1'b1, 32'd7, 32'd8, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0, 1'b1);

        // c) edge: the end of a loop, BNE is not taken because the forwarded rs1 is 20 like rs2
        check_br("PRED 3", OP_BNE, 1'b1, 32'd1, 32'd20, 2'b10, 2'b00, 10'd100, 15'h7FFD, 1'b0, 10'd0, 1'b1);

        // d) edge: behind the last slot comes slot 0
        check_br("PRED 4", OP_BLT, 1'b1, 32'd8, 32'd7, 2'b00, 2'b00, 10'd1023, 15'h7FFD, 1'b0, 10'd0, 1'b1);

        //NOT A BRANCH

        // a) edge: the same bits with is_branch off, like in a bubble, must not redirect
        check_br("NOT 1", OP_BEQ, 1'b0, 32'd7, 32'd7, 2'b00, 2'b00, 10'd100, 15'd5, 1'b0, 10'd0);

        //DOT PRODUCTS

        // a) normal: DP4S, each word has its own word of rs3, 2*4 2*3 2*2 2*1
        check_dot("DOT 1", OP_DP4S, 2'd0, 2'b00, 2'b00, {{4{16'd8}}, {4{16'd6}}, {4{16'd4}}, {4{16'd2}}});

        // b) normal: DP4SB with idx 2, all of them use the 3s
        check_dot("DOT 2", OP_DP4SB, 2'd2, 2'b00, 2'b00, {16{16'd6}});

        // c) normal: rs2 from MEM, only the low byte of each word is not 0 there, it is 20
        check_dot("DOT 3", OP_DP4S, 2'd0, 2'b10, 2'b00, {48'd0, 16'd80, 48'd0, 16'd60, 48'd0, 16'd40, 48'd0, 16'd20});

        // d) edge: rs3 from WB, the word is picked after the forwarding, 2 * 0002_0005 is 4 in byte 2 and 10 in byte 0
        check_dot("DOT 4", OP_DP4SB, 2'd3, 2'b00, 2'b01, {4{16'd0, 16'd4, 16'd0, 16'd10}});

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
