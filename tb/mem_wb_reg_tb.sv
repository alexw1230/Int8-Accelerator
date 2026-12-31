`timescale 1ns / 1ps

module mem_wb_reg_tb import core_params_pkg::*, pipeline_consts_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic [31:0] mem_instr, wb_instr;
    logic [PC_W-1:0] mem_pc, wb_pc;
    logic mem_valid, mem_write_en, mem_halt;
    logic wb_valid, wb_write_en, wb_halt;
    logic [4:0] mem_dest_reg, wb_dest_reg;
    logic [127:0] mem_result, wb_result;

    mem_wb_reg dut (
        .clk(clk),
        .rst(rst),
        .mem_instr(mem_instr),
        .mem_valid(mem_valid),
        .mem_write_en(mem_write_en),
        .mem_halt(mem_halt),
        .mem_pc(mem_pc),
        .mem_result(mem_result),
        .mem_dest_reg(mem_dest_reg),
        .wb_instr(wb_instr),
        .wb_valid(wb_valid),
        .wb_write_en(wb_write_en),
        .wb_halt(wb_halt),
        .wb_pc(wb_pc),
        .wb_result(wb_result),
        .wb_dest_reg(wb_dest_reg)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //control fields {instr, valid, write_en, halt}
    //B is A with every bit flipped, so each bit is seen at 0 and 1
    localparam logic [34:0] CTL_A = {32'h5A5A_A5A5, 3'b101};
    localparam logic [34:0] CTL_B = ~CTL_A;
    localparam logic [34:0] BUBBLE = {NOP_INSTR, 3'd0};
    //data fields {pc, result, dest_reg}
    localparam logic [142:0] DAT_A = {10'd341, 128'h0123_4567_89AB_CDEF_0123_4567_89AB_CDEF, 5'd21};
    localparam logic [142:0] DAT_B = ~DAT_A;

    //apply inputs, one clock edge, then check every register output
    task automatic check(
        input string name,
        input logic r, // rst
        input logic [34:0] ctl, // control fields in
        input logic [142:0] dat, // data fields in
        input logic [34:0] exp_ctl,
        input logic [142:0] exp_dat // ignored for a bubble
    );
        logic [34:0] got_ctl;
        logic [142:0] got_dat;
        logic ok;

        rst = r;
        {mem_instr, mem_valid, mem_write_en, mem_halt} = ctl;
        {mem_pc, mem_result, mem_dest_reg} = dat;
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;//outputs settle after the edge

        num_tests++;

        got_ctl = {wb_instr, wb_valid, wb_write_en, wb_halt};
        got_dat = {wb_pc, wb_result, wb_dest_reg};

        //check if res is correct
        ok = (got_ctl === exp_ctl) &&
             (exp_ctl === BUBBLE || got_dat === exp_dat);

        if (ok) begin
            $display("PASS %-8s instr=%h valid=%b", name, wb_instr, wb_valid);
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

        // a) edge: reset gives a bubble no matter what MEM holds, so nothing gets written
        check("RST 1", 1'b1, CTL_A, DAT_A, BUBBLE, '0);

        //CAPTURE

        // a) normal: every field moves on to WB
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
