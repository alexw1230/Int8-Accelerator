`timescale 1ns / 1ps

module host_ctrl_tb import core_params_pkg::*, host_bus_pkg::*;;
    localparam logic [15:0] IMEM = 16'h0000;
    localparam logic [15:0] DMEM = 16'h4000;
    localparam logic [15:0] REGS = 16'h8000;
    localparam int RUN_CYCLES = 100; // how long the pretend core runs

    // DUT signals
    logic clk;
    logic rst;
    logic [BUS_W-1:0] bus_addr;
    logic bus_we, bus_re;
    logic [31:0] bus_wdata, bus_rdata;
    logic bus_rvalid;
    logic core_rst;
    logic load_en;
    logic [PC_W-1:0] load_addr;
    logic [31:0] load_instr;
    logic data_load_en;
    logic [DADDR_W-1:0] data_load_addr;
    logic [127:0] data_load_line, data_read_line;
    logic halted;
    logic [31:0] cycles, retired, stalls, branches, mispredicts;

    host_ctrl dut (
        .clk(clk),
        .rst(rst),
        .bus_addr(bus_addr),
        .bus_we(bus_we),
        .bus_re(bus_re),
        .bus_wdata(bus_wdata),
        .bus_rdata(bus_rdata),
        .bus_rvalid(bus_rvalid),
        .core_rst(core_rst),
        .load_en(load_en),
        .load_addr(load_addr),
        .load_instr(load_instr),
        .data_load_en(data_load_en),
        .data_load_addr(data_load_addr),
        .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .halted(halted),
        .cycles(cycles),
        .retired(retired),
        .stalls(stalls),
        .branches(branches),
        .mispredicts(mispredicts)
    );

    //the real memories
    logic [31:0] rd_instr;
    logic [PC_W-1:0] rd_addr;
    logic [127:0] rd_line;

    imem u_imem (
        .clk(clk),
        .rd_en(1'b1),
        .rd_addr(rd_addr),
        .rd_instr(rd_instr),
        .wr_en(load_en),
        .wr_addr(load_addr),
        .wr_instr(load_instr)
    );

    dmem u_dmem (
        .clk(clk),
        .rd_addr(data_load_addr),
        .rd_line(rd_line),
        .wr_en(data_load_en),
        .wr_addr(data_load_addr),
        .wr_line(data_load_line),
        .host_line(data_read_line)
    );

    //a pretend core, halts after RUN_CYCLES cycles
    always @(posedge clk) begin
        if (core_rst) begin
            halted <= 1'b0;
            cycles <= 32'd0;
        end else if (~halted) begin
            cycles <= cycles + 32'd1;
            halted <= (cycles == RUN_CYCLES - 1);
        end
    end
    assign retired = 32'h11112222;
    assign stalls = 32'h33334444;
    assign branches = 32'h55556666;
    assign mispredicts = 32'h77778888;

    //counters
    int num_tests = 0;
    int num_errors = 0;
    int in_reset = 0; // edges with core_rst on in a row

    //one clock edge
    task automatic tick();
        #5;
        in_reset = core_rst ? in_reset + 1 : 0;
        clk = 1'b1;
        #5;
        clk = 1'b0;
        #1;
    endtask

    task automatic write(input logic [15:0] addr, input logic [31:0] value);
        bus_addr = addr;
        bus_wdata = value;
        bus_we = 1'b1;
        tick();
        bus_we = 1'b0;
        bus_addr = 16'hFFFF; // only there for one cycle
        bus_wdata = 32'hDEADDEAD;
    endtask

    task automatic write_line(input int k, input logic [127:0] value);
        for (int i = 0; i < 4; i++) begin
            write(DMEM + 16'(4 * k + i), value[32*i +: 32]);
        end
    endtask

    task automatic report(input string name, input logic ok, input logic [31:0] got, input logic [31:0] exp);
        num_tests++;
        if (ok) begin
            $display("PASS %-10s %h", name, got);
        end else begin
            num_errors++;
            $display("FAIL %-10s got %h exp %h", name, got, exp);
        end
    endtask

    //read one word, the answer has to come exactly once
    task automatic check_read(input string name, input logic [15:0] addr, input logic [31:0] exp);
        logic [31:0] got;
        int answers;

        got = 'x;
        answers = 0;
        bus_addr = addr;
        bus_re = 1'b1;
        repeat (6) begin
            tick();
            bus_re = 1'b0;
            bus_addr = 16'hFFFF;
            if (bus_rvalid) begin
                got = bus_rdata;
                answers++;
            end
        end
        report(name, (got === exp) && (answers == 1), got, exp);
    endtask

    task automatic check_line(input string name, input int k, input logic [127:0] exp);
        for (int i = 0; i < 4; i++) begin
            check_read(name, DMEM + 16'(4 * k + i), exp[32*i +: 32]);
        end
    endtask

    task automatic check_instr(input string name, input int k, input logic [31:0] exp);
        rd_addr = k[PC_W-1:0];
        tick();
        report(name, rd_instr === exp, rd_instr, exp);
    endtask

    localparam logic [127:0] A = 128'h0123_4567_89AB_CDEF_1357_9BDF_0246_8ACE;
    localparam logic [127:0] B = 128'hB3B3_B3B3_B2B2_B2B2_B1B1_B1B1_B0B0_B0B0;

    // Test cases
    initial begin
        clk = 1'b0;
        rst = 1'b1;
        bus_addr = '0;
        bus_we = 1'b0;
        bus_re = 1'b0;
        bus_wdata = '0;
        rd_addr = '0;
        #1;
        repeat (2) begin
            tick();
        end
        rst = 1'b0;
        tick();

        //AFTER RESET

        // a) normal: the core waits in reset until it is started
        repeat (100) begin
            tick();
        end
        report("RST 1", core_rst === 1'b1, 32'(core_rst), 32'd1);
        check_read("RST 2", REGS + REG_CONTROL, 32'h0000_0000);

        // b) normal: how big the memories are
        check_read("SIZES", REGS + REG_SIZES, {16'(DMEM_DEPTH), 16'(IMEM_DEPTH)});

        //MEMORIES

        // a) normal and edge: first, some and last instruction, right behind each other
        write(IMEM + 16'd0, 32'hFE000000);
        write(IMEM + 16'd1, 32'h89ABCDEF);
        write(IMEM + 16'd1023, 32'h76543210);
        check_instr("IMEM 1", 0, 32'hFE000000);
        check_instr("IMEM 2", 1, 32'h89ABCDEF);
        check_instr("IMEM 3", 1023, 32'h76543210);

        // b) normal and edge: lines right behind each other, and the last one
        write_line(0, A);
        write_line(1, B);
        write_line(1023, ~A);
        check_line("DMEM 1", 0, A);
        check_line("DMEM 2", 1, B);
        check_line("DMEM 3", 1023, ~A);

        // c) edge: the two do not get into each other
        check_instr("IMEM 4", 0, 32'hFE000000);
        write(IMEM + 16'd3, 32'h00000003);
        check_line("DMEM 4", 0, A);

        // d) edge: 3 words are not a line yet
        write(DMEM + 16'd4, 32'd1);
        write(DMEM + 16'd5, 32'd2);
        write(DMEM + 16'd6, 32'd3);
        check_line("DMEM 5", 1, B);

        //START

        // a) normal: start, it is running and the reset was long enough
        write(REGS + REG_CONTROL, 32'd1);
        check_read("START 1", REGS + REG_CONTROL, 32'h0001_0002);
        while (core_rst) begin
            tick();
        end
        check_read("START 2", REGS + REG_CONTROL, 32'h0001_0002);

        // b) edge: writes to the memories are ignored now
        write(IMEM + 16'd1, 32'hBAD0BAD0);
        write_line(1, {4{32'hBAD0BAD0}});

        // c) normal: done, and the counters are the ones of the core
        repeat (RUN_CYCLES) begin
            tick();
        end
        check_read("DONE 1", REGS + REG_CONTROL, 32'h0001_0001);
        check_read("DONE 2", REGS + REG_CYCLES, 32'(RUN_CYCLES));
        check_read("DONE 3", REGS + REG_RETIRED, 32'h11112222);
        check_read("DONE 4", REGS + REG_STALLS, 32'h33334444);
        check_read("DONE 5", REGS + REG_BRANCHES, 32'h55556666);
        check_read("DONE 6", REGS + REG_MISPREDICTS, 32'h77778888);
        check_instr("DONE 7", 1, 32'h89ABCDEF);
        check_line("DONE 8", 1, B);

        // d) normal: a halted core gives the memories back, no reset needed
        write(IMEM + 16'd1, 32'h00000001);
        write_line(1, ~B);
        check_instr("DONE 9", 1, 32'h00000001);
        check_line("DONE 10", 1, ~B);

        // e) edge: again right after it is done, it must not look done from the last time
        bus_addr = REGS + REG_CONTROL;
        bus_wdata = 32'd1;
        bus_we = 1'b1;
        tick();
        bus_we = 1'b0;
        check_read("AGAIN 1", REGS + REG_CONTROL, 32'h0002_0002);
        while (core_rst) begin
            tick();
        end
        report("AGAIN 2", in_reset >= 32, 32'(in_reset), 32'd32);

        //STOP

        // a) normal: a program that never ends can be stopped, and that is not a start
        repeat (10) begin
            tick();
        end
        write(REGS + REG_CONTROL, 32'd0);
        tick();
        report("STOP 1", core_rst === 1'b1, 32'(core_rst), 32'd1);
        repeat (300) begin
            tick();
        end
        check_read("STOP 2", REGS + REG_CONTROL, 32'h0002_0000);

        // b) edge: writing anywhere else in the registers does not start it
        write(REGS + REG_CYCLES, 32'd1);
        check_read("STOP 3", REGS + REG_CONTROL, 32'h0002_0000);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
