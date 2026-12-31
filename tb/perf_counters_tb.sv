`timescale 1ns / 1ps

module perf_counters_tb;

    // DUT signals
    logic clk;
    logic rst;
    logic wb_valid, wb_halt;
    logic stall;
    logic ex_branch, ex_mispredict;
    logic halted;
    logic [31:0] cycles, retired, stalls, branches, mispredicts;

    perf_counters dut (
        .clk(clk),
        .rst(rst),
        .wb_valid(wb_valid),
        .wb_halt(wb_halt),
        .stall(stall),
        .ex_branch(ex_branch),
        .ex_mispredict(ex_mispredict),
        .halted(halted),
        .cycles(cycles),
        .retired(retired),
        .stalls(stalls),
        .branches(branches),
        .mispredicts(mispredicts)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //hold the inputs for some clock edges, then check every counter
    task automatic check(
        input string name,
        input logic r, // rst
        input int edges,
        input logic [4:0] on, // {wb_valid, wb_halt, stall, ex_branch, ex_mispredict}
        input logic exp_halted,
        input int exp_cycles,
        input int exp_retired,
        input int exp_stalls,
        input int exp_branches,
        input int exp_mispredicts
    );
        logic ok;

        rst = r;
        {wb_valid, wb_halt, stall, ex_branch, ex_mispredict} = on;
        repeat (edges) begin
            #5;
            clk = 1'b1;
            #5;
            clk = 1'b0;
        end
        #1;//outputs settle after the last edge

        num_tests++;

        //check if res is correct
        ok = (halted === exp_halted) &&
             (cycles === exp_cycles) &&
             (retired === exp_retired) &&
             (stalls === exp_stalls) &&
             (branches === exp_branches) &&
             (mispredicts === exp_mispredicts);

        if (ok) begin
            $display("PASS %-8s halted=%b cycles=%0d retired=%0d stalls=%0d branches=%0d mispredicts=%0d",
                     name, halted, cycles, retired, stalls, branches, mispredicts);
        end else begin
            num_errors++;
            $display("FAIL %-8s rst=%b on=%b for %0d edges", name, r, on, edges);
            $display("    got halted=%b cycles=%0d retired=%0d stalls=%0d branches=%0d mispredicts=%0d",
                     halted, cycles, retired, stalls, branches, mispredicts);
            $display("    exp halted=%b cycles=%0d retired=%0d stalls=%0d branches=%0d mispredicts=%0d",
                     exp_halted, exp_cycles, exp_retired, exp_stalls, exp_branches, exp_mispredicts);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        #1;

        //RESET

        // a) edge: reset wins even with everything on
        check("RST 1", 1'b1, 1, 5'b11111, 1'b0, 0, 0, 0, 0, 0);

        //COUNT

        // a) normal: a bubble in WB, only cycles moves
        check("CNT 1", 1'b0, 1, 5'b00000, 1'b0, 1, 0, 0, 0, 0);

        // b) normal: a real instruction in WB
        check("CNT 2", 1'b0, 1, 5'b10000, 1'b0, 2, 1, 0, 0, 0);

        // c) normal: a stall while an older instruction finishes
        check("CNT 3", 1'b0, 1, 5'b10100, 1'b0, 3, 2, 1, 0, 0);

        // d) normal: a branch that was predicted right
        check("CNT 4", 1'b0, 1, 5'b10010, 1'b0, 4, 3, 1, 1, 0);

        // e) normal: a branch that was not
        check("CNT 5", 1'b0, 1, 5'b10011, 1'b0, 5, 4, 1, 2, 1);

        // f) edge: 300 more cycles, so a counter that is too narrow would wrap
        check("CNT 6", 1'b0, 300, 5'b10111, 1'b0, 305, 304, 301, 302, 301);

        //HALT

        // a) normal: HALT in WB still counts as a cycle and an instruction, then halted sets
        check("HALT 1", 1'b0, 1, 5'b11000, 1'b1, 306, 305, 301, 302, 301);

        // b) edge: everything on after that, nothing counts and halted stays
        check("HALT 2", 1'b0, 5, 5'b10111, 1'b1, 306, 305, 301, 302, 301);

        //RUN AGAIN

        // a) edge: reset clears halted and every counter
        check("RST 2", 1'b1, 1, 5'b00000, 1'b0, 0, 0, 0, 0, 0);

        // b) normal: and counting starts over
        check("CNT 7", 1'b0, 2, 5'b10000, 1'b0, 2, 2, 0, 0, 0);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
