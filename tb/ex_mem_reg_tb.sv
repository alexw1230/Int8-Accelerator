`timescale 1ns / 1ps

module ex_mem_reg_tb import core_params_pkg::*, pipeline_consts_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic [31:0] ex_instr, mem_instr;
    logic [PC_W-1:0] ex_pc, mem_pc;
    logic ex_valid, ex_is_mul, ex_is_load, ex_is_store, ex_write_en, ex_halt;
    logic ex_fwd_acc, ex_fwd_store, ex_fwd_line;
    logic [DADDR_W-1:0] ex_addr;
    logic [127:0] ex_store_line;
    logic mem_valid, mem_is_mul, mem_is_load, mem_is_store, mem_write_en, mem_halt;
    logic mem_fwd_acc, mem_fwd_store, mem_fwd_line;
    logic [DADDR_W-1:0] mem_addr;
    logic [127:0] mem_store_line;
    logic [4:0] ex_dest_reg, mem_dest_reg;
    logic [127:0] ex_alu_result, ex_acc, ex_prod_int, ex_prod_outer;
    logic [127:0] mem_alu_result, mem_acc, mem_prod_int, mem_prod_outer;
    logic [135:0] ex_prod_mid, mem_prod_mid;
    logic [255:0] ex_prod_dot, mem_prod_dot;

    ex_mem_reg dut (
        .clk(clk),
        .rst(rst),
        .ex_instr(ex_instr),
        .ex_valid(ex_valid),
        .ex_is_mul(ex_is_mul),
        .ex_is_load(ex_is_load),
        .ex_is_store(ex_is_store),
        .ex_fwd_acc(ex_fwd_acc),
        .ex_fwd_store(ex_fwd_store),
        .ex_fwd_line(ex_fwd_line),
        .ex_addr(ex_addr),
        .ex_store_line(ex_store_line),
        .ex_write_en(ex_write_en),
        .ex_halt(ex_halt),
        .ex_pc(ex_pc),
        .ex_alu_result(ex_alu_result),
        .ex_acc(ex_acc),
        .ex_prod_int(ex_prod_int),
        .ex_prod_outer(ex_prod_outer),
        .ex_prod_mid(ex_prod_mid),
        .ex_prod_dot(ex_prod_dot),
        .ex_dest_reg(ex_dest_reg),
        .mem_instr(mem_instr),
        .mem_valid(mem_valid),
        .mem_is_mul(mem_is_mul),
        .mem_is_load(mem_is_load),
        .mem_is_store(mem_is_store),
        .mem_fwd_acc(mem_fwd_acc),
        .mem_fwd_store(mem_fwd_store),
        .mem_fwd_line(mem_fwd_line),
        .mem_addr(mem_addr),
        .mem_store_line(mem_store_line),
        .mem_write_en(mem_write_en),
        .mem_halt(mem_halt),
        .mem_pc(mem_pc),
        .mem_alu_result(mem_alu_result),
        .mem_acc(mem_acc),
        .mem_prod_int(mem_prod_int),
        .mem_prod_outer(mem_prod_outer),
        .mem_prod_mid(mem_prod_mid),
        .mem_prod_dot(mem_prod_dot),
        .mem_dest_reg(mem_dest_reg)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //control fields {instr, valid, is_mul, is_load, is_store, fwd_acc, fwd_store, fwd_line, write_en, halt}
    //B is A with every bit flipped, so each bit is seen at 0 and 1
    localparam logic [40:0] CTL_A = {32'h5A5A_A5A5, 9'b1_0101_0101};
    localparam logic [40:0] CTL_B = ~CTL_A;
    localparam logic [40:0] BUBBLE = {NOP_INSTR, 9'd0};
    //data fields {pc, alu_result, acc, prod_int, prod_outer, prod_mid, prod_dot, addr, store_line, dest_reg}
    localparam logic [1056:0] DAT_A = {10'd341, {4{32'h1111_1111}}, {4{32'h2222_2222}}, {4{32'h3333_3333}},
        {4{32'h4444_4444}}, {4{34'h1_5555_5555}}, {16{16'h7777}}, 10'd682, {4{32'h6666_6666}}, 5'd21};
    localparam logic [1056:0] DAT_B = ~DAT_A;

    //apply inputs, one clock edge, then check every register output
    task automatic check(
        input string name,
        input logic r, // rst
        input logic [40:0] ctl, // control fields in
        input logic [1056:0] dat, // data fields in
        input logic [40:0] exp_ctl,
        input logic [1056:0] exp_dat // ignored for a bubble
    );
        logic [40:0] got_ctl;
        logic [1056:0] got_dat;
        logic ok;

        rst = r;
        {ex_instr, ex_valid, ex_is_mul, ex_is_load, ex_is_store,
            ex_fwd_acc, ex_fwd_store, ex_fwd_line, ex_write_en, ex_halt} = ctl;
        {ex_pc, ex_alu_result, ex_acc, ex_prod_int, ex_prod_outer, ex_prod_mid,
            ex_prod_dot, ex_addr, ex_store_line, ex_dest_reg} = dat;
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;//outputs settle after the edge

        num_tests++;

        got_ctl = {mem_instr, mem_valid, mem_is_mul, mem_is_load, mem_is_store,
            mem_fwd_acc, mem_fwd_store, mem_fwd_line, mem_write_en, mem_halt};
        got_dat = {mem_pc, mem_alu_result, mem_acc, mem_prod_int, mem_prod_outer, mem_prod_mid,
            mem_prod_dot, mem_addr, mem_store_line, mem_dest_reg};

        //check if res is correct
        ok = (got_ctl === exp_ctl) &&
             (exp_ctl === BUBBLE || got_dat === exp_dat);

        if (ok) begin
            $display("PASS %-8s instr=%h valid=%b", name, mem_instr, mem_valid);
        end else begin
            num_errors++;
            $display("FAIL %-8s rst=%b", name, r);
            $display("    got control %h data %h", got_ctl, got_dat);
            $display("    exp control %h data %h", exp_ctl, exp_dat);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        #1;

        //RESET

        // a) edge: reset gives a bubble no matter what EX holds
        check("RST 1", 1'b1, CTL_A, DAT_A, BUBBLE, '0);

        //CAPTURE

        // a) normal: every field moves on to MEM
        check("CAP 1", 1'b0, CTL_A, DAT_A, CTL_A, DAT_A);

        // b) edge: again with every bit flipped, catches stuck or swapped fields
        check("CAP 2", 1'b0, CTL_B, DAT_B, CTL_B, DAT_B);

        //RESET MID RUN

        // a) edge: reset clears it again
        check("RST 2", 1'b1, CTL_B, DAT_B, BUBBLE, '0);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
