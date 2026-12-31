`timescale 1ns / 1ps

module branch_predictor_tb import core_params_pkg::*;;

    // DUT signals
    logic clk;
    logic rst;
    logic [PC_W-1:0] pc;
    logic pred_taken;
    logic [PC_W-1:0] pred_target;
    logic ex_is_branch, ex_taken;
    logic [PC_W-1:0] ex_pc, ex_target;

    branch_predictor dut (
        .clk(clk),
        .rst(rst),
        .pc(pc),
        .pred_taken(pred_taken),
        .pred_target(pred_target),
        .ex_is_branch(ex_is_branch),
        .ex_taken(ex_taken),
        .ex_pc(ex_pc),
        .ex_target(ex_target)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //one clock edge
    task automatic tick();
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;
    endtask

    //one instruction in EX, then a bubble so the table is up to date
    task automatic in_ex(input logic is_branch, input logic taken, input logic [9:0] at, input logic [9:0] target);
        ex_is_branch = is_branch;
        ex_taken = taken;
        ex_pc = at;
        ex_target = target;
        tick();
        ex_is_branch = 1'b0;
        tick();
    endtask

    //look up a pc, the lookup has no clock
    task automatic check(
        input string name,
        input logic [9:0] look,
        input logic exp_taken,
        input logic [9:0] exp_target // only if taken
    );
        logic ok;

        pc = look;
        #1;

        num_tests++;

        //check if res is correct
        ok = (pred_taken === exp_taken) &&
             (!exp_taken || pred_target === exp_target);

        if (ok) begin
            $display("PASS %-8s pc=%0d taken=%b target=%0d", name, pc, pred_taken, pred_target);
        end else begin
            num_errors++;
            $display("FAIL %-8s pc=%0d", name, pc);
            $display("    got taken=%b target=%0d", pred_taken, pred_target);
            $display("    exp taken=%b target=%0d", exp_taken, exp_target);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        rst = 1'b1;
        pc = '0;
        ex_is_branch = 1'b0;
        ex_taken = 1'b0;
        ex_pc = '0;
        ex_target = '0;
        #1;
        repeat (PRED_DEPTH) begin
            tick();
        end
        rst = 1'b0;

        //NEW BRANCHES

        // a) normal: nothing is known after reset
        check("NEW 1", 10'd100, 1'b0, 10'd0);

        // b) normal: the branch at 100 goes to 90, next time it is predicted
        in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        check("NEW 2", 10'd100, 1'b1, 10'd90);

        // c) normal: its neighbor is not
        check("NEW 3", 10'd101, 1'b0, 10'd0);

        // d) edge: a branch that is not taken gets no entry, one time taken later is a new branch
        in_ex(1'b1, 1'b0, 10'd200, 10'd300);
        check("NEW 4", 10'd200, 1'b0, 10'd0);
        in_ex(1'b1, 1'b1, 10'd200, 10'd300);
        check("NEW 5", 10'd200, 1'b1, 10'd300);

        // e) edge: something that is not a branch changes nothing
        in_ex(1'b0, 1'b1, 10'd50, 10'd60);
        check("NEW 6", 10'd50, 1'b0, 10'd0);

        // f) edge: every bit of the pc and the target is kept
        in_ex(1'b1, 1'b1, 10'd1023, 10'd682);
        check("NEW 7", 10'd1023, 1'b1, 10'd682);

        //COUNTER, the branch at 100 is at 2 now

        // a) normal: a new branch only needs to be wrong once, 2 -> 1
        in_ex(1'b1, 1'b0, 10'd100, 10'd90);
        check("CNT 1", 10'd100, 1'b0, 10'd0);

        // b) normal: and right once to come back, 1 -> 2
        in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        check("CNT 2", 10'd100, 1'b1, 10'd90);

        // c) normal: after a loop it stays taken when the loop ends, 3 -> 2
        in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        in_ex(1'b1, 1'b0, 10'd100, 10'd90);
        check("CNT 3", 10'd100, 1'b1, 10'd90);

        // d) edge: it stops at 3, after 4 more times taken 2 wrong ones still turn it around
        repeat (4) begin
            in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        end
        in_ex(1'b1, 1'b0, 10'd100, 10'd90);
        check("CNT 4", 10'd100, 1'b1, 10'd90);
        in_ex(1'b1, 1'b0, 10'd100, 10'd90);
        check("CNT 5", 10'd100, 1'b0, 10'd0);

        // e) edge: and it stops at 0, after 4 more times not taken it needs 2 to come back
        repeat (4) begin
            in_ex(1'b1, 1'b0, 10'd100, 10'd90);
        end
        in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        check("CNT 6", 10'd100, 1'b0, 10'd0);
        in_ex(1'b1, 1'b1, 10'd100, 10'd90);
        check("CNT 7", 10'd100, 1'b1, 10'd90);

        //SAME ENTRY, 132 has the same low 5 bits as 100

        // a) edge: 132 must not use what 100 did
        check("TAG 1", 10'd132, 1'b0, 10'd0);

        // b) edge: 132 not taken leaves 100 alone
        in_ex(1'b1, 1'b0, 10'd132, 10'd140);
        check("TAG 2", 10'd100, 1'b1, 10'd90);

        // c) edge: 132 taken throws 100 out
        in_ex(1'b1, 1'b1, 10'd132, 10'd140);
        check("TAG 3", 10'd132, 1'b1, 10'd140);
        check("TAG 4", 10'd100, 1'b0, 10'd0);

        // d) normal: the others are still there
        check("TAG 5", 10'd200, 1'b1, 10'd300);

        //TIMING OF THE UPDATE

        // a) edge: one edge after EX the table still has the old answer, one more and it has the new one
        ex_is_branch = 1'b1;
        ex_taken = 1'b1;
        ex_pc = 10'd7;
        ex_target = 10'd3;
        tick();
        ex_is_branch = 1'b0;
        check("UPD 1", 10'd7, 1'b0, 10'd0);
        tick();
        check("UPD 2", 10'd7, 1'b1, 10'd3);

        // b) edge: two branches right behind each other both get in
        ex_is_branch = 1'b1;
        ex_pc = 10'd8;
        ex_target = 10'd20;
        tick();
        ex_pc = 10'd9;
        ex_target = 10'd21;
        tick();
        ex_is_branch = 1'b0;
        tick();
        check("UPD 3", 10'd8, 1'b1, 10'd20);
        check("UPD 4", 10'd9, 1'b1, 10'd21);

        //RESET

        // a) edge: reset forgets everything, also the branch that is in EX when it starts
        ex_is_branch = 1'b1;
        ex_pc = 10'd10;
        rst = 1'b1;
        repeat (PRED_DEPTH) begin
            tick();
        end
        ex_is_branch = 1'b0;
        rst = 1'b0;
        tick();
        check("RST 1", 10'd200, 1'b0, 10'd0);
        check("RST 2", 10'd1023, 1'b0, 10'd0);
        check("RST 3", 10'd10, 1'b0, 10'd0);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
