`timescale 1ns / 1ps

module id_ex_reg_tb import core_params_pkg::*, pipeline_consts_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic stall;
    logic redirect;
    logic [31:0] id_instr, ex_instr;
    logic [PC_W-1:0] id_pc, ex_pc;
    logic id_valid, ex_valid;
    logic [127:0] id_rs1_data, id_rs2_data, id_rs3_data;
    logic [127:0] ex_rs1_data, ex_rs2_data, ex_rs3_data;
    logic id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem;
    logic id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb;
    logic ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem;
    logic ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb;
    logic id_fwd_acc, id_fwd_store, ex_fwd_acc, ex_fwd_store;
    logic id_is_mul, id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch, id_pred, id_write_en, id_halt;
    logic ex_is_mul, ex_is_load, ex_is_store, ex_is_addi, ex_is_rdcnt, ex_is_branch, ex_pred, ex_write_en, ex_halt;
    logic [14:0] id_imm, ex_imm;
    logic [4:0] id_dest_reg, ex_dest_reg;

    id_ex_reg dut (
        .clk(clk),
        .rst(rst),
        .stall(stall),
        .redirect(redirect),
        .id_instr(id_instr),
        .id_pc(id_pc),
        .id_valid(id_valid),
        .id_rs1_data(id_rs1_data),
        .id_rs2_data(id_rs2_data),
        .id_rs3_data(id_rs3_data),
        .id_fwd_rs1_mem(id_fwd_rs1_mem),
        .id_fwd_rs2_mem(id_fwd_rs2_mem),
        .id_fwd_rs3_mem(id_fwd_rs3_mem),
        .id_fwd_rs1_wb(id_fwd_rs1_wb),
        .id_fwd_rs2_wb(id_fwd_rs2_wb),
        .id_fwd_rs3_wb(id_fwd_rs3_wb),
        .id_fwd_acc(id_fwd_acc),
        .id_fwd_store(id_fwd_store),
        .id_is_load(id_is_load),
        .id_is_store(id_is_store),
        .id_is_addi(id_is_addi),
        .id_is_rdcnt(id_is_rdcnt),
        .id_is_branch(id_is_branch),
        .id_pred(id_pred),
        .id_imm(id_imm),
        .id_is_mul(id_is_mul),
        .id_write_en(id_write_en),
        .id_halt(id_halt),
        .id_dest_reg(id_dest_reg),
        .ex_instr(ex_instr),
        .ex_pc(ex_pc),
        .ex_valid(ex_valid),
        .ex_rs1_data(ex_rs1_data),
        .ex_rs2_data(ex_rs2_data),
        .ex_rs3_data(ex_rs3_data),
        .ex_fwd_rs1_mem(ex_fwd_rs1_mem),
        .ex_fwd_rs2_mem(ex_fwd_rs2_mem),
        .ex_fwd_rs3_mem(ex_fwd_rs3_mem),
        .ex_fwd_rs1_wb(ex_fwd_rs1_wb),
        .ex_fwd_rs2_wb(ex_fwd_rs2_wb),
        .ex_fwd_rs3_wb(ex_fwd_rs3_wb),
        .ex_fwd_acc(ex_fwd_acc),
        .ex_fwd_store(ex_fwd_store),
        .ex_is_load(ex_is_load),
        .ex_is_store(ex_is_store),
        .ex_is_addi(ex_is_addi),
        .ex_is_rdcnt(ex_is_rdcnt),
        .ex_is_branch(ex_is_branch),
        .ex_pred(ex_pred),
        .ex_imm(ex_imm),
        .ex_is_mul(ex_is_mul),
        .ex_write_en(ex_write_en),
        .ex_halt(ex_halt),
        .ex_dest_reg(ex_dest_reg)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //control fields {instr, valid, the 6 fwd selects, fwd_acc, fwd_store,
    //is_mul, is_load, is_store, is_addi, is_rdcnt, is_branch, pred, write_en, halt}
    //B is A with every bit flipped, so each bit is seen at 0 and 1
    localparam logic [49:0] CTL_A = {32'h5A5A_A5A5, 18'b01_0101_0101_0101_0101};
    localparam logic [49:0] CTL_B = ~CTL_A;
    localparam logic [49:0] BUBBLE = {NOP_INSTR, 18'd0};
    //data fields {pc, rs1_data, rs2_data, rs3_data, imm, dest_reg}
    localparam logic [413:0] DAT_A = {10'd341, 128'h1111_1111_1111_1111_1111_1111_1111_1111,
        128'h2222_2222_2222_2222_2222_2222_2222_2222, 128'h3333_3333_3333_3333_3333_3333_3333_3333,
        15'h5555, 5'd21};
    localparam logic [413:0] DAT_B = ~DAT_A;

    //apply inputs, one clock edge, then check every register output
    task automatic check(
        input string name,
        input logic r, // rst
        input logic s, // stall
        input logic rd, // redirect
        input logic [49:0] ctl, // control fields in
        input logic [413:0] dat, // data fields in
        input logic [49:0] exp_ctl,
        input logic [413:0] exp_dat // ignored for a bubble
    );
        logic [49:0] got_ctl;
        logic [413:0] got_dat;
        logic ok;

        rst = r;
        stall = s;
        redirect = rd;
        {id_instr, id_valid, id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem,
            id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb,
            id_fwd_acc, id_fwd_store, id_is_mul, id_is_load, id_is_store, id_is_addi, id_is_rdcnt,
            id_is_branch, id_pred, id_write_en, id_halt} = ctl;
        {id_pc, id_rs1_data, id_rs2_data, id_rs3_data, id_imm, id_dest_reg} = dat;
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;//outputs settle after the edge

        num_tests++;

        got_ctl = {ex_instr, ex_valid, ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem,
            ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb,
            ex_fwd_acc, ex_fwd_store, ex_is_mul, ex_is_load, ex_is_store, ex_is_addi, ex_is_rdcnt,
            ex_is_branch, ex_pred, ex_write_en, ex_halt};
        got_dat = {ex_pc, ex_rs1_data, ex_rs2_data, ex_rs3_data, ex_imm, ex_dest_reg};

        //check if res is correct
        ok = (got_ctl === exp_ctl) &&
             (exp_ctl === BUBBLE || got_dat === exp_dat);

        if (ok) begin
            $display("PASS %-8s instr=%h valid=%b", name, ex_instr, ex_valid);
        end else begin
            num_errors++;
            $display("FAIL %-8s rst=%b stall=%b redirect=%b", name, r, s, rd);
            $display("    got control %h data %h", got_ctl, got_dat);
            $display("    exp control %h data %h", exp_ctl, exp_dat);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        #1;

        //RESET

        // a) edge: reset gives a bubble no matter what ID holds
        check("RST 1", 1'b1, 1'b0, 1'b0, CTL_A, DAT_A, BUBBLE, '0);

        //CAPTURE

        // a) normal: every field moves on to EX
        check("CAP 1", 1'b0, 1'b0, 1'b0, CTL_A, DAT_A, CTL_A, DAT_A);

        // b) edge: again with every bit flipped, catches stuck or swapped fields
        check("CAP 2", 1'b0, 1'b0, 1'b0, CTL_B, DAT_B, CTL_B, DAT_B);

        //BUBBLES

        // a) normal: a stall puts a bubble in EX, it does not hold the old instruction
        check("BUB 1", 1'b0, 1'b1, 1'b0, CTL_A, DAT_A, BUBBLE, '0);

        // b) normal: the instruction that waited goes through once the stall ends
        check("BUB 2", 1'b0, 1'b0, 1'b0, CTL_A, DAT_A, CTL_A, DAT_A);

        // c) normal: a wrong prediction throws out the instruction in ID
        check("BUB 3", 1'b0, 1'b0, 1'b1, CTL_B, DAT_B, BUBBLE, '0);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
