`timescale 1ns / 1ps

module dmem_tb import core_params_pkg::*;;

    // DUT signals
    logic clk;
    logic [DADDR_W-1:0] rd_addr;
    logic [127:0] rd_line;
    logic wr_en;
    logic [DADDR_W-1:0] wr_addr;
    logic [127:0] wr_line;
    logic [127:0] host_line;

    dmem dut (
        .clk(clk),
        .rd_addr(rd_addr),
        .rd_line(rd_line),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_line(wr_line),
        .host_line(host_line)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //values written during the tests, JUNK must never land
    localparam logic [127:0] A = 128'h0123_4567_89AB_CDEF_1357_9BDF_0246_8ACE;
    localparam logic [127:0] B = 128'hB3B3_B3B3_B2B2_B2B2_B1B1_B1B1_B0B0_B0B0;
    localparam logic [127:0] JUNK = {8{16'hBAD0}};

    //filler for line k, every word has the line number and which word it is
    function automatic logic [127:0] fill(input logic [9:0] k);
        return {20'hAAAA3, 2'b0, k, 20'hAAAA2, 2'b0, k, 20'hAAAA1, 2'b0, k, 20'hAAAA0, 2'b0, k};
    endfunction

    //one clock edge
    task automatic tick();
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
    endtask

    //apply inputs, check the output did not move before the edge, then check it after
    task automatic check(
        input string name,
        input int ra, // rd_addr
        input logic we, // wr_en
        input int wa, // wr_addr
        input logic [127:0] wl, // wr_line
        input logic [127:0] exp
    );
        logic [127:0] old, pre;
        logic ok;

        old = rd_line;
        rd_addr = ra[DADDR_W-1:0];
        wr_en = we;
        wr_addr = wa[DADDR_W-1:0];
        wr_line = wl;
        #1;
        pre = rd_line;
        tick();

        num_tests++;

        //check if res is correct
        ok = (pre === old) && (rd_line === exp);

        if (ok) begin
            $display("PASS %-8s line=%0d data=%h", name, ra, rd_line);
        end else begin
            num_errors++;
            $display("FAIL %-8s line=%0d wr_en=%b wr_addr=%0d wr_line=%h", name, ra, we, wa, wl);
            $display("    before the edge got %h exp %h", pre, old);
            $display("    after the edge  got %h exp %h", rd_line, exp);
        end
    endtask

    //read line ha through the write port while a load reads line ra
    task automatic check_host(input string name, input int ha, input logic we, input logic [127:0] wl, input int ra,
                              input logic [127:0] exp, input logic [127:0] exp_load);
        logic ok;

        rd_addr = ra[DADDR_W-1:0];
        wr_en = we;
        wr_addr = ha[DADDR_W-1:0];
        wr_line = wl;
        tick();

        num_tests++;

        //check if res is correct
        ok = (host_line === exp) && (rd_line === exp_load);

        if (ok) begin
            $display("PASS %-8s line=%0d data=%h", name, ha, host_line);
        end else begin
            num_errors++;
            $display("FAIL %-8s line=%0d", name, ha);
            $display("    host got %h exp %h", host_line, exp);
            $display("    load got %h exp %h", rd_line, exp_load);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        rd_addr = '0;
        #1;
        //fill every line, then read line 100 once so the output starts at a known value
        wr_en = 1'b1;
        for (int k = 0; k < DMEM_DEPTH; k++) begin
            wr_addr = k[DADDR_W-1:0];
            wr_line = fill(k[9:0]);
            tick();
        end
        wr_en = 1'b0;
        rd_addr = 10'd100;
        tick();

        //READ

        // a) normal: line 5 comes out after the edge, not before it
        check("READ 1", 5, 1'b0, 0, '0, fill(10'd5));

        // b) normal: the next line on the next edge, one load per cycle
        check("READ 2", 6, 1'b0, 0, '0, fill(10'd6));

        // c) edge: lowest line
        check("READ 3", 0, 1'b0, 0, '0, fill(10'd0));

        // d) edge: highest line, every address bit is 1
        check("READ 4", 1023, 1'b0, 0, '0, fill(10'd1023));

        // e) edge: line 512, only the top address bit is 1
        // if the address was cut short this would read line 0
        check("READ 5", 512, 1'b0, 0, '0, fill(10'd512));

        //WRITE

        // a) normal: store to line 7 while a load reads line 8, the load is not disturbed
        check("WRITE 1", 8, 1'b1, 7, A, fill(10'd8));

        // b) normal: line 7 has the new value, all 128 bits of it
        check("WRITE 2", 7, 1'b0, 0, '0, A);

        // c) edge: every bit flipped, so each one is written as 0 and as 1
        check("WRITE 3", 8, 1'b1, 7, ~A, fill(10'd8));

        // d) edge: and read back
        check("WRITE 4", 7, 1'b0, 0, '0, ~A);

        // e) edge: wr_en 0 with junk aimed at line 10
        check("WRITE 5", 11, 1'b0, 10, JUNK, fill(10'd11));

        // f) edge: line 10 was not written
        check("WRITE 6", 10, 1'b0, 0, '0, fill(10'd10));

        //SAME LINE ON THE SAME EDGE

        // a) edge: a load of line 9 right behind a store to it still gets the old line
        check("SAME 1", 9, 1'b1, 9, B, fill(10'd9));

        // b) edge: one edge later the new one is there
        check("SAME 2", 9, 1'b0, 0, '0, B);

        //BACK TO BACK STORES

        // a) normal: two stores in a row to different lines
        check("B2B 1", 100, 1'b1, 20, A, fill(10'd100));

        // b) edge: the second one, while the first is read back
        check("B2B 2", 20, 1'b1, 21, B, A);

        // c) edge: both stay
        check("B2B 3", 21, 1'b0, 0, '0, B);

        //THE PC, reads through the write port

        // a) normal: line 30 comes out there, and the load next to it still gets its own line
        check_host("HOST 1", 30, 1'b0, JUNK, 31, fill(10'd30), fill(10'd31));

        // b) edge: highest line, and nothing was written to line 30 by reading it
        check_host("HOST 2", 1023, 1'b0, JUNK, 30, fill(10'd1023), fill(10'd30));

        // c) edge: a write gives the old line, and the new one after that
        check_host("HOST 3", 40, 1'b1, A, 41, fill(10'd40), fill(10'd41));
        check_host("HOST 4", 40, 1'b0, JUNK, 40, A, A);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
