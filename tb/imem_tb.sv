`timescale 1ns / 1ps

module imem_tb import core_params_pkg::*, isa_opcodes_pkg::*;;

    // DUT signals
    logic clk;
    logic rd_en;
    logic [PC_W-1:0] rd_addr;
    logic [31:0] rd_instr;
    logic wr_en;
    logic [PC_W-1:0] wr_addr;
    logic [31:0] wr_instr;

    imem dut (
        .clk(clk),
        .rd_en(rd_en),
        .rd_addr(rd_addr),
        .rd_instr(rd_instr),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_instr(wr_instr)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //program file, loaded into here first and then through port B
    logic [31:0] prog [0:IMEM_DEPTH-1];

    //values written during the tests, JUNK must never land
    localparam logic [31:0] N7 = 32'h7777_0007;
    localparam logic [31:0] N9 = 32'h9999_0009;
    localparam logic [31:0] JUNK = 32'hBAD0_BAD0;

    //filler for slot k, the slot number is at both ends
    function automatic logic [31:0] fill(input logic [9:0] k);
        return {k, 12'hABC, k};
    endfunction

    //one clock edge
    task automatic tick();
        #5;
        clk = 1'b1;
        #5;
        clk = 1'b0;
    endtask

    //write one slot through port B
    task automatic load(input int slot, input logic [31:0] instr);
        wr_en = 1'b1;
        wr_addr = slot[PC_W-1:0];
        wr_instr = instr;
        tick();
        wr_en = 1'b0;
    endtask

    //apply inputs, check the output did not move before the edge, then check it after
    task automatic check(
        input string name,
        input logic re, // rd_en
        input int ra, // rd_addr
        input logic we, // wr_en
        input int wa, // wr_addr
        input logic [31:0] wi, // wr_instr
        input logic [31:0] exp
    );
        logic [31:0] old, pre;
        logic ok;

        old = rd_instr;
        rd_en = re;
        rd_addr = ra[PC_W-1:0];
        wr_en = we;
        wr_addr = wa[PC_W-1:0];
        wr_instr = wi;
        #1;
        pre = rd_instr;
        tick();

        num_tests++;

        //check if res is correct
        ok = (pre === old) && (rd_instr === exp);

        if (ok) begin
            $display("PASS %-8s rd_en=%b slot=%0d instr=%h", name, re, ra, rd_instr);
        end else begin
            num_errors++;
            $display("FAIL %-8s rd_en=%b slot=%0d wr_en=%b wr_slot=%0d wr_instr=%h", name, re, ra, we, wa, wi);
            $display("    before the edge got %h exp %h", pre, old);
            $display("    after the edge  got %h exp %h", rd_instr, exp);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        rd_en = 1'b0;
        rd_addr = '0;
        wr_en = 1'b0;
        wr_addr = '0;
        wr_instr = '0;
        #1;
        //fill every slot, then read slot 100 once so the output starts at a known value
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            load(k, fill(k[9:0]));
        end
        rd_en = 1'b1;
        rd_addr = 10'd100;
        tick();

        //READ

        // a) normal: slot 5 comes out after the edge, not before it
        check("READ 1", 1'b1, 5, 1'b0, 0, '0, fill(10'd5));

        // b) normal: the next slot on the next edge, one instruction per cycle
        check("READ 2", 1'b1, 6, 1'b0, 0, '0, fill(10'd6));

        // c) edge: lowest slot
        check("READ 3", 1'b1, 0, 1'b0, 0, '0, fill(10'd0));

        // d) edge: highest slot, every address bit is 1
        check("READ 4", 1'b1, 1023, 1'b0, 0, '0, fill(10'd1023));

        // e) edge: slot 512, only the top address bit is 1
        // if the address was cut short this would read slot 0
        check("READ 5", 1'b1, 512, 1'b0, 0, '0, fill(10'd512));

        //STALL

        // a) normal: rd_en 0 with a new address keeps slot 512
        check("HOLD 1", 1'b0, 20, 1'b0, 0, '0, fill(10'd512));

        // b) edge: still held on a second edge with another address
        check("HOLD 2", 1'b0, 21, 1'b0, 0, '0, fill(10'd512));

        // c) normal: rd_en back on, fetch picks up at the current address
        check("HOLD 3", 1'b1, 20, 1'b0, 0, '0, fill(10'd20));

        //LOAD PORT

        // a) normal: write slot 7 while fetching slot 8, the fetch is not disturbed
        check("LOAD 1", 1'b1, 8, 1'b1, 7, N7, fill(10'd8));

        // b) normal: slot 7 has the new value
        check("LOAD 2", 1'b1, 7, 1'b0, 0, '0, N7);

        // c) edge: write slot 9 while fetch is stalled, the output holds
        check("LOAD 3", 1'b0, 9, 1'b1, 9, N9, N7);

        // d) edge: and the write still landed, so it does not depend on rd_en
        check("LOAD 4", 1'b1, 9, 1'b0, 0, '0, N9);

        // e) edge: wr_en 0 with junk aimed at slot 10
        check("LOAD 5", 1'b1, 11, 1'b0, 10, JUNK, fill(10'd11));

        // f) edge: slot 10 was not written
        check("LOAD 6", 1'b1, 10, 1'b0, 0, '0, fill(10'd10));

        //OLD PROGRAM FILE

        //fill with HALT, read the 25bit main.mem over it, then load it all through port B
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            prog[k] = HALT_INSTR;
        end
        $readmemb("main.mem", prog);
        rd_en = 1'b0;
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            load(k, prog[k]);
        end

        // a) normal: slot 0 is LI $1, 0, 0x0007 with 7 zeros added on top
        // if this gets fe000000, main.mem was not found
        check("OLD 1", 1'b1, 0, 1'b0, 0, '0, {7'd0, 25'b0_000_0000000000000111_00001});

        // b) edge: slot 47 is MLHCU $29, $1, 28, its old top bits are 11 and the 7 new ones are still 0
        check("OLD 2", 1'b1, 47, 1'b0, 0, '0, {7'd0, 25'b11_00001010_11100_00001_11101});

        // c) edge: slot 64 is right after the 64 lines of the file, so it is HALT
        check("OLD 3", 1'b1, 64, 1'b0, 0, '0, 32'hFE00_0000);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
