`timescale 1ns / 1ps

module mem_stage_tb import core_params_pkg::*, isa_opcodes_pkg::*;;

    // DUT signals
    logic clk;
    logic [DADDR_W-1:0] ex_addr;
    logic [31:0] mem_instr;
    logic mem_is_mul, mem_is_load, mem_is_store;
    logic mem_fwd_acc, mem_fwd_store, mem_fwd_line;
    logic [127:0] mem_alu_result, mem_acc;
    logic [127:0] mem_prod_int, mem_prod_outer;
    logic [135:0] mem_prod_mid;
    logic [255:0] mem_prod_dot;
    logic [DADDR_W-1:0] mem_addr;
    logic [127:0] mem_store_line;
    logic [127:0] wb_result;
    logic host_on;
    logic data_load_en;
    logic [DADDR_W-1:0] data_load_addr;
    logic [127:0] data_load_line;
    logic [127:0] data_read_line;
    logic [127:0] mem_result;

    mem_stage dut (
        .clk(clk),
        .ex_addr(ex_addr),
        .mem_instr(mem_instr),
        .mem_is_mul(mem_is_mul),
        .mem_is_load(mem_is_load),
        .mem_is_store(mem_is_store),
        .mem_fwd_acc(mem_fwd_acc),
        .mem_fwd_store(mem_fwd_store),
        .mem_fwd_line(mem_fwd_line),
        .mem_alu_result(mem_alu_result),
        .mem_acc(mem_acc),
        .mem_prod_int(mem_prod_int),
        .mem_prod_outer(mem_prod_outer),
        .mem_prod_mid(mem_prod_mid),
        .mem_prod_dot(mem_prod_dot),
        .mem_addr(mem_addr),
        .mem_store_line(mem_store_line),
        .wb_result(wb_result),
        .host_on(host_on),
        .data_load_en(data_load_en),
        .data_load_addr(data_load_addr),
        .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .mem_result(mem_result)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //accumulators, the same in every word
    localparam logic [127:0] A = {4{32'd10}}; // from EX/MEM
    localparam logic [127:0] W = {4{32'd100}}; // from WB
    localparam logic [127:0] BIG = {4{32'h7FFF_FFFE}};
    localparam logic [127:0] S = 128'h0123_4567_89AB_CDEF_1357_9BDF_0246_8ACE; // line to store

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

    //one cycle: check what MEM gives for this instruction, then a clock edge
    //the products, the ALU result and the line to store never change, only which ones get used
    task automatic check(
        input string name,
        input logic [31:0] instr,
        input logic [2:0] kind, // {mul, load, store}
        input logic [2:0] fwd, // {acc, store, line}
        input logic [9:0] addr, // mem_addr
        input logic [127:0] wb, // wb_result
        input logic [9:0] next_addr, // address of the instruction behind it, in EX
        input logic [127:0] exp
    );
        mem_instr = instr;
        {mem_is_mul, mem_is_load, mem_is_store} = kind;
        {mem_fwd_acc, mem_fwd_store, mem_fwd_line} = fwd;
        mem_addr = addr;
        wb_result = wb;
        ex_addr = next_addr;
        #5;

        num_tests++;

        //check if res is correct
        if (mem_result === exp) begin
            $display("PASS %-8s fwd=%b res=%h", name, fwd, mem_result);
        end else begin
            num_errors++;
            $display("FAIL %-8s instr=%h kind=%b fwd=%b addr=%0d wb=%h", name, instr, kind, fwd, addr, wb);
            $display("    got %h", mem_result);
            $display("    exp %h", exp);
        end
        tick();
    endtask

    //the PC reads a line, the core is stopped then
    task automatic check_host(input string name, input logic [9:0] addr, input logic [127:0] exp);
        host_on = 1'b1;
        data_load_addr = addr;
        tick();

        num_tests++;

        //check if res is correct
        if (data_read_line === exp) begin
            $display("PASS %-8s line=%0d data=%h", name, addr, data_read_line);
        end else begin
            num_errors++;
            $display("FAIL %-8s line=%0d", name, addr);
            $display("    got %h", data_read_line);
            $display("    exp %h", exp);
        end
    endtask

    // Test cases
    initial begin
        clk = 1'b0;
        ex_addr = '0;
        mem_instr = '0;
        {mem_is_mul, mem_is_load, mem_is_store} = 3'b000;
        {mem_fwd_acc, mem_fwd_store, mem_fwd_line} = 3'b000;
        mem_addr = '0;
        wb_result = '0;
        mem_alu_result = {4{32'hA1A1_A1A1}};
        mem_acc = A;
        mem_prod_int = {4{32'd6}};
        mem_prod_outer = {2{64'd15}};
        mem_prod_mid = {2{34'd2, 34'd1}}; // counts as (2 + 1) * 2^17 = 6_0000
        mem_prod_dot = {4{16'd4, 16'd3, 16'd2, 16'd1}}; // counts as 10 in every word
        mem_store_line = S;
        #1;
        //fill the memory through the load port
        host_on = 1'b1;
        data_load_en = 1'b1;
        for (int k = 0; k < DMEM_DEPTH; k++) begin
            data_load_addr = k[DADDR_W-1:0];
            data_load_line = fill(k[9:0]);
            tick();
        end
        data_load_en = 1'b0;
        host_on = 1'b0;
        data_load_addr = 10'd700; // the core must not care about it from here on

        //NOT A MULTIPLY

        // a) normal: AU $4, $1, $2, the ALU result from EX goes through untouched
        check("ALU 1", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b000, 10'd0, W, 10'd0,
            {4{32'hA1A1_A1A1}});

        //MULTIPLY

        // a) normal: SIMALS adds, 10 + 6 = 16
        check("MUL 1", {7'd0, 2'b10, 3'b000, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {4{32'd16}});

        // b) normal: SIMSLS subtracts, 10 - 6 = 4
        check("MUL 2", {7'd0, 2'b10, 3'b010, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {4{32'd4}});

        // c) normal: SLMALS adds all the pieces, A_0000_000A + 15 + 6_0000 = A_0006_0019
        check("MUL 3", {7'd0, 2'b10, 3'b100, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {2{64'h0000_000A_0006_0019}});

        // d) edge: MLHU has no accumulator, the products come out as they are
        check("MUL 4", {7'd0, 2'b11, 4'b0000, 4'b1001, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {4{32'd6}});

        // e) normal: DP4S adds its 4 products, 10 + 10 = 20
        check("MUL 5", {OP_DP4S, 5'd0, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {4{32'd20}});

        // f) edge: DP4SB with idx 2 has the bit on that means subtract in the old ones, it must still add
        check("MUL 6", {OP_DP4SB, 5'd2, 5'd3, 5'd2, 5'd1, 5'd4}, 3'b100, 3'b000, 10'd0, W, 10'd0,
            {4{32'd20}});

        //ACCUMULATOR FROM WB

        // a) normal: SIMALS right behind a multiply into the same reg, 100 + 6 = 106
        check("ACC 1", {7'd0, 2'b10, 3'b000, 5'd3, 5'd2, 5'd4, 5'd4}, 3'b100, 3'b100, 10'd0, W, 10'd0,
            {4{32'd106}});

        // b) normal: same with SLMALS, 64_0000_0064 + 15 + 6_0000 = 64_0006_0073
        check("ACC 2", {7'd0, 2'b10, 3'b100, 5'd3, 5'd2, 5'd4, 5'd4}, 3'b100, 3'b100, 10'd0, W, 10'd0,
            {2{64'h0000_0064_0006_0073}});

        // c) normal: same with DP4SB, 100 + 10 = 110
        check("ACC 3", {OP_DP4SB, 5'd0, 5'd3, 5'd2, 5'd4, 5'd4}, 3'b100, 3'b100, 10'd0, W, 10'd0,
            {4{32'd110}});

        // d) edge: the forwarded value saturates like any other, 7FFF_FFFE + 6 -> 7FFF_FFFF
        // the next instruction is a load of line 3
        check("ACC 4", {7'd0, 2'b10, 3'b000, 5'd3, 5'd2, 5'd4, 5'd4}, 3'b100, 3'b100, 10'd0, BIG, 10'd3,
            {4{32'h7FFF_FFFF}});

        //LOAD

        // a) normal: line 3, its address was in EX during the last test
        check("LD 1", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b000, 10'd3, W, 10'd1023,
            fill(10'd3));

        // b) edge: right behind it a load of the highest line
        check("LD 2", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b000, 10'd1023, W, 10'd0,
            fill(10'd1023));

        //STORE

        // a) normal: store to line 5, with a load of line 5 right behind it in EX
        // the line shows up as the result so WB can forward it
        check("ST 1", {OP_ST, 10'd0, 5'd2, 5'd1, 5'd0}, 3'b001, 3'b000, 10'd5, W, 10'd5,
            S);

        // b) edge: that load takes the line from WB, dmem still gave it the old one
        check("LD 3", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b001, 10'd5, S, 10'd5,
            S);

        // c) normal: one load later line 5 comes out of dmem
        check("LD 4", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b000, 10'd5, W, 10'd0,
            S);

        // d) normal: store right behind the multiply that made the line, it comes from WB
        check("ST 2", {OP_ST, 10'd0, 5'd2, 5'd1, 5'd0}, 3'b001, 3'b010, 10'd6, W, 10'd0,
            W);

        // e) edge: an AU with line 6 left on the store inputs must not write it
        check("ST 3", {7'd0, 2'b11, 4'b0000, 4'b0010, 5'd2, 5'd1, 5'd4}, 3'b000, 3'b000, 10'd6, BIG, 10'd4,
            {4{32'hA1A1_A1A1}});

        // f) edge: line 4, next to the two stores, was not touched
        check("LD 5", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b000, 10'd4, W, 10'd6,
            fill(10'd4));

        // g) edge: line 6 still has the forwarded value
        check("LD 6", {OP_LD, 15'd0, 5'd1, 5'd4}, 3'b010, 3'b000, 10'd6, BIG, 10'd0,
            W);

        //THE PC, while the core is stopped

        // a) normal: it reads what was loaded, and the line the core stored
        {mem_is_mul, mem_is_load, mem_is_store} = 3'b000;
        check_host("HOST 1", 10'd3, fill(10'd3));
        check_host("HOST 2", 10'd5, S);

        // b) edge: nothing the core did ended up at the address of the PC
        check_host("HOST 3", 10'd700, fill(10'd700));

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
