`timescale 1ns / 1ps

module if_stage_tb import core_params_pkg::*, isa_opcodes_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic stall;
    logic redirect;
    logic [PC_W-1:0] redirect_pc;
    logic ex_is_branch, ex_taken;
    logic [PC_W-1:0] ex_pc, ex_target;
    logic id_halt;
    logic load_en;
    logic [PC_W-1:0] load_addr;
    logic [31:0] load_instr;
    logic [PC_W-1:0] if_pc;
    logic if_valid, if_pred;
    logic halting;
    logic [31:0] id_instr;
    logic [PC_W-1:0] id_pc;
    logic id_valid, id_pred;

    //the stage and its register together, like in the top level
    if_stage dut (
        .clk(clk),
        .rst(rst),
        .stall(stall),
        .redirect(redirect),
        .redirect_pc(redirect_pc),
        .ex_is_branch(ex_is_branch),
        .ex_taken(ex_taken),
        .ex_pc(ex_pc),
        .ex_target(ex_target),
        .id_halt(id_halt),
        .load_en(load_en),
        .load_addr(load_addr),
        .load_instr(load_instr),
        .if_pc(if_pc),
        .if_valid(if_valid),
        .if_pred(if_pred),
        .halting(halting),
        .id_instr(id_instr)
    );

    if_id_reg u_if_id (
        .clk(clk),
        .rst(rst),
        .stall(stall),
        .if_pc(if_pc),
        .if_valid(if_valid),
        .if_pred(if_pred),
        .id_pc(id_pc),
        .id_valid(id_valid),
        .id_pred(id_pred)
    );

    //stand in for the HALT decode in ID
    assign id_halt = id_valid && (id_instr[31:25] == OP_HALT);

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //what each slot holds, HALT in slot 12 and the slot number everywhere else
    function automatic logic [31:0] slot(input logic [9:0] k);
        if (k == 10'd12) begin
            return HALT_INSTR;
        end
        return {7'd0, k, 5'h15, k};
    endfunction

    //one clock edge
    task automatic tick();
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;
    endtask

    //apply inputs, one clock edge, then check what is in IF and ID
    task automatic check(
        input string name,
        input logic r, // rst
        input logic s, // stall
        input logic rd, // redirect
        input logic [9:0] rd_pc, // redirect_pc
        input logic [9:0] exp_if_pc,
        input logic exp_valid, // 0 = bubble in ID
        input logic [9:0] exp_id_pc, // ignored for a bubble
        input logic exp_halting,
        input logic exp_pred = 1'b0 // the instruction in ID was predicted taken, ignored for a bubble
    );
        logic ok;

        rst = r;
        stall = s;
        redirect = rd;
        redirect_pc = rd_pc;
        tick();
        redirect = 1'b0; // the branch left EX, so now if_pc is the next slot
        #1;

        num_tests++;

        //check if res is correct
        ok = (if_pc === exp_if_pc) &&
             (id_valid === exp_valid) &&
             (halting === exp_halting) &&
             (!exp_valid || (id_pc === exp_id_pc && id_instr === slot(exp_id_pc) && id_pred === exp_pred));

        if (ok) begin
            $display("PASS %-8s IF pc=%0d  ID valid=%b pc=%0d pred=%b  halting=%b", name, if_pc, id_valid, id_pc, id_pred, halting);
        end else begin
            num_errors++;
            $display("FAIL %-8s rst=%b stall=%b redirect=%b to %0d", name, r, s, rd, rd_pc);
            $display("    got IF pc=%0d  ID valid=%b pc=%0d instr=%h pred=%b  halting=%b", if_pc, id_valid, id_pc, id_instr, id_pred, halting);
            $display("    exp IF pc=%0d  ID valid=%b pc=%0d instr=%h pred=%b  halting=%b", exp_if_pc, exp_valid, exp_id_pc, slot(exp_id_pc), exp_pred, exp_halting);
        end
    endtask

    //a taken branch goes through EX while fetch waits, so the predictor knows it from now on
    task automatic teach(input logic [9:0] at, input logic [9:0] target);
        stall = 1'b1;
        ex_is_branch = 1'b1;
        ex_taken = 1'b1;
        ex_pc = at;
        ex_target = target;
        tick();
        ex_is_branch = 1'b0;
        tick();
        stall = 1'b0;
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        rst = 1'b1;
        stall = 1'b0;
        redirect = 1'b0;
        redirect_pc = '0;
        ex_is_branch = 1'b0;
        ex_taken = 1'b0;
        ex_pc = '0;
        ex_target = '0;
        #1;
        //load the program while in reset
        load_en = 1'b1;
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            load_addr = k[PC_W-1:0];
            load_instr = slot(k[9:0]);
            tick();
        end
        load_en = 1'b0;

        //RESET AND FETCH

        // a) edge: in reset the pc is 0 and ID holds a bubble
        check("FETCH 1", 1'b1, 1'b0, 1'b0, 10'd0, 10'd0, 1'b0, 10'd0, 1'b0);

        // b) normal: first edge out of reset, slot 0 is in ID and slot 1 is being fetched
        check("FETCH 2", 1'b0, 1'b0, 1'b0, 10'd0, 10'd1, 1'b1, 10'd0, 1'b0);

        // c) normal: one instruction per cycle after that
        check("FETCH 3", 1'b0, 1'b0, 1'b0, 10'd0, 10'd2, 1'b1, 10'd1, 1'b0);

        //STALL

        // a) normal: both stages hold
        check("STALL 1", 1'b0, 1'b1, 1'b0, 10'd0, 10'd2, 1'b1, 10'd1, 1'b0);

        // b) edge: and hold again on a second edge
        check("STALL 2", 1'b0, 1'b1, 1'b0, 10'd0, 10'd2, 1'b1, 10'd1, 1'b0);

        // c) normal: fetch goes on with slot 2, nothing skipped or repeated
        check("STALL 3", 1'b0, 1'b0, 1'b0, 10'd0, 10'd3, 1'b1, 10'd2, 1'b0);

        //REDIRECT, the branch in EX was predicted wrong

        // a) normal: jump ahead to 20, it is in ID after the same edge and nothing was lost in between
        check("BR 1", 1'b0, 1'b0, 1'b1, 10'd20, 10'd21, 1'b1, 10'd20, 1'b0);

        // b) normal: fetch goes on behind the target, 21 is not skipped or repeated
        check("BR 2", 1'b0, 1'b0, 1'b0, 10'd0, 10'd22, 1'b1, 10'd21, 1'b0);

        // c) normal: jump back to 5
        check("BR 3", 1'b0, 1'b0, 1'b1, 10'd5, 10'd6, 1'b1, 10'd5, 1'b0);

        // d) edge: a stall behind the target holds the target and not the slot from before the jump
        check("BR 4", 1'b0, 1'b1, 1'b0, 10'd0, 10'd6, 1'b1, 10'd5, 1'b0);

        // e) edge: jump to the highest slot, the pc wraps to 0
        check("BR 5", 1'b0, 1'b0, 1'b1, 10'd1023, 10'd0, 1'b1, 10'd1023, 1'b0);

        // f) edge: and slot 0 comes next
        check("BR 6", 1'b0, 1'b0, 1'b0, 10'd0, 10'd1, 1'b1, 10'd0, 1'b0);

        //HALT, slot 12

        // a) normal: jump right to it, HALT is in ID and halting is not set yet
        check("HALT 1", 1'b0, 1'b0, 1'b1, 10'd12, 10'd13, 1'b1, 10'd12, 1'b0);

        // b) normal: HALT moves on, halting sets and a bubble follows it instead of slot 13
        check("HALT 2", 1'b0, 1'b0, 1'b0, 10'd0, 10'd13, 1'b0, 10'd0, 1'b1);

        // c) edge: HALT is out of ID now, so only the flag is keeping fetch stopped
        check("HALT 3", 1'b0, 1'b0, 1'b0, 10'd0, 10'd13, 1'b0, 10'd0, 1'b1);

        // d) edge: reset clears the flag
        check("HALT 4", 1'b1, 1'b0, 1'b0, 10'd0, 10'd0, 1'b0, 10'd0, 1'b0);

        // e) edge: and fetch starts over from slot 0
        check("HALT 5", 1'b0, 1'b0, 1'b0, 10'd0, 10'd1, 1'b1, 10'd0, 1'b0);

        //HALT BEHIND A REDIRECT

        // a) normal: jump to the HALT again
        check("LOOP 1", 1'b0, 1'b0, 1'b1, 10'd12, 10'd13, 1'b1, 10'd12, 1'b0);

        // b) edge: the branch ahead of it is taken while HALT is in ID, so the target is fetched and halting must not set
        check("LOOP 2", 1'b0, 1'b0, 1'b1, 10'd8, 10'd9, 1'b1, 10'd8, 1'b0);

        // c) edge: fetch keeps going from there
        check("LOOP 3", 1'b0, 1'b0, 1'b0, 10'd0, 10'd10, 1'b1, 10'd9, 1'b0);

        //PREDICTION, 30 is a branch that went to 20

        // a) normal: 29 is in ID and 30 is being fetched
        teach(10'd30, 10'd20);
        check("PRED 1", 1'b0, 1'b0, 1'b1, 10'd29, 10'd30, 1'b1, 10'd29, 1'b0);

        // b) normal: 30 is in ID and marked, and 20 is already being fetched
        check("PRED 2", 1'b0, 1'b0, 1'b0, 10'd0, 10'd20, 1'b1, 10'd30, 1'b0, 1'b1);

        // c) normal: 20 comes right behind it with nothing lost, and is not marked itself
        check("PRED 3", 1'b0, 1'b0, 1'b0, 10'd0, 10'd21, 1'b1, 10'd20, 1'b0);

        // d) edge: a stall while 30 is being fetched, it must not jump ahead yet
        check("PRED 4", 1'b0, 1'b0, 1'b1, 10'd29, 10'd30, 1'b1, 10'd29, 1'b0);
        check("PRED 5", 1'b0, 1'b1, 1'b0, 10'd0, 10'd30, 1'b1, 10'd29, 1'b0);
        check("PRED 6", 1'b0, 1'b0, 1'b0, 10'd0, 10'd20, 1'b1, 10'd30, 1'b0, 1'b1);

        // e) edge: a redirect while 30 is being fetched, the older branch wins
        check("PRED 7", 1'b0, 1'b0, 1'b1, 10'd29, 10'd30, 1'b1, 10'd29, 1'b0);
        check("PRED 8", 1'b0, 1'b0, 1'b1, 10'd40, 10'd41, 1'b1, 10'd40, 1'b0);

        // f) edge: a redirect right to 30, there was no time to look it up
        check("PRED 9", 1'b0, 1'b0, 1'b1, 10'd30, 10'd31, 1'b1, 10'd30, 1'b0);

        // g) edge: a known branch right behind the HALT in slot 12 does not start fetch again
        teach(10'd13, 10'd50);
        check("PRED 10", 1'b0, 1'b0, 1'b1, 10'd12, 10'd13, 1'b1, 10'd12, 1'b0);
        check("PRED 11", 1'b0, 1'b0, 1'b0, 10'd0, 10'd13, 1'b0, 10'd0, 1'b1);
        check("PRED 12", 1'b0, 1'b0, 1'b0, 10'd0, 10'd13, 1'b0, 10'd0, 1'b1);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
