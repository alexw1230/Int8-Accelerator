`timescale 1ns / 1ps

module host_link_tb import host_bus_pkg::*;;
    localparam int GAP = 500; // the real one is 10 ms, that takes too long to simulate
    localparam int BYTE_CLKS = 20; // cycles from one byte to the next

    // DUT signals
    logic clk;
    logic rst;
    logic [7:0] rx_data;
    logic rx_valid;
    logic [7:0] tx_data;
    logic tx_valid;
    logic tx_ready;
    logic [BUS_W-1:0] bus_addr;
    logic bus_we, bus_re;
    logic [31:0] bus_wdata, bus_rdata;
    logic bus_rvalid;

    host_link #(.GAP(GAP)) dut (
        .clk(clk),
        .rst(rst),
        .rx_data(rx_data),
        .rx_valid(rx_valid),
        .tx_data(tx_data),
        .tx_valid(tx_valid),
        .tx_ready(tx_ready),
        .bus_addr(bus_addr),
        .bus_we(bus_we),
        .bus_re(bus_re),
        .bus_wdata(bus_wdata),
        .bus_rdata(bus_rdata),
        .bus_rvalid(bus_rvalid)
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

    //what is on the other end of the bus, a memory that takes 3 cycles to read
    logic [31:0] mem [0:65535];
    int writes, reads;
    logic [2:0] waiting = 3'b000;
    logic [BUS_W-1:0] asked;

    always @(posedge clk) begin
        waiting <= {waiting[1:0], bus_re};
        if (bus_re) begin
            asked <= bus_addr;
            reads++;
        end
        if (bus_we) begin
            mem[bus_addr] <= bus_wdata;
            writes++;
        end
    end

    assign bus_rvalid = waiting[2];
    assign bus_rdata = bus_rvalid ? mem[asked] : 32'hDEADDEAD; // only there for one cycle

    //the serial port on the way out, busy for a while after every byte
    logic [7:0] answer [$];
    int busy = 0;

    assign tx_ready = (busy == 0);
    always @(posedge clk) begin
        if (tx_valid && tx_ready) begin
            answer.push_back(tx_data);
            busy <= 7;
        end else if (busy != 0) begin
            busy <= busy - 1;
        end
    end

    //crc one bit at a time, straight from the definition
    function automatic logic [15:0] crc16(input logic [7:0] bytes [$], input int first);
        crc16 = 16'hFFFF;
        for (int i = first; i < bytes.size(); i++) begin
            for (int b = 7; b >= 0; b--) begin
                crc16 = {crc16[14:0], 1'b0} ^ ((crc16[15] ^ bytes[i][b]) ? 16'h1021 : 16'h0000);
            end
        end
    endfunction

    //the message that send() sends and the answer it should get, data is start, start + step, ...
    logic [7:0] msg [$];
    logic [7:0] exp [$];

    task automatic build(input logic wr, input logic [6:0] tag, input logic [15:0] addr, input logic [15:0] count,
                         input logic [31:0] start, input logic [31:0] step);
        logic [31:0] value;
        logic [15:0] crc;

        msg.delete();
        exp.delete();
        msg.push_back(8'hA5);
        msg.push_back({wr, tag});
        msg.push_back(addr[7:0]);
        msg.push_back(addr[15:8]);
        msg.push_back(count[7:0]);
        msg.push_back(count[15:8]);
        exp.push_back(8'h5A);
        exp.push_back({wr, tag});
        value = start;
        for (int i = 0; i < count; i++) begin
            for (int b = 0; b < 4; b++) begin
                if (wr) begin
                    msg.push_back(value[8*b +: 8]);
                end else begin
                    exp.push_back(value[8*b +: 8]);
                end
            end
            value += step;
        end
        crc = crc16(msg, 1);
        msg.push_back(crc[15:8]);
        msg.push_back(crc[7:0]);
        crc = crc16(exp, 1);
        exp.push_back(crc[15:8]);
        exp.push_back(crc[7:0]);
    endtask

    task automatic send_byte(input logic [7:0] value);
        rx_data = value;
        rx_valid = 1'b1;
        tick();
        rx_valid = 1'b0;
        rx_data = 8'hEE; // only there for one cycle
        repeat (BYTE_CLKS - 1) begin
            tick();
        end
    endtask

    task automatic send();
        foreach (msg[i]) begin
            send_byte(msg[i]);
        end
    endtask

    //compare the answer and how often the bus was used since the last check
    task automatic check(input string name, input logic answered, input int exp_writes, input int exp_reads);
        logic ok;
        int size;

        //long enough for the answer, and for giving up on half a message
        repeat (GAP + 100 + 60 * exp_reads) begin
            tick();
        end

        num_tests++;

        //check if res is correct
        size = answered ? exp.size() : 0;
        ok = (answer.size() == size) && (writes == exp_writes) && (reads == exp_reads);
        for (int i = 0; ok && i < size; i++) begin
            ok = (answer[i] === exp[i]);
        end

        if (ok) begin
            $display("PASS %-10s answer=%0d bytes, writes=%0d reads=%0d", name, answer.size(), writes, reads);
        end else begin
            num_errors++;
            $display("FAIL %-10s", name);
            $display("    got answer=%0d bytes, writes=%0d reads=%0d", answer.size(), writes, reads);
            $display("    exp answer=%0d bytes, writes=%0d reads=%0d", size, exp_writes, exp_reads);
        end
        answer.delete();
        writes = 0;
        reads = 0;
    endtask

    //check words in the memory behind the bus
    task automatic check_mem(input string name, input int addr, input int count, input logic [31:0] start, input logic [31:0] step);
        logic [31:0] value;
        int wrong;

        num_tests++;
        value = start;
        wrong = 0;
        for (int i = 0; i < count; i++) begin
            wrong += int'(mem[addr + i] !== value);
            value += step;
        end

        if (wrong == 0) begin
            $display("PASS %-10s %0d words from %h", name, count, 16'(addr));
        end else begin
            num_errors++;
            $display("FAIL %-10s %0d of %0d words from %h are wrong", name, wrong, count, 16'(addr));
        end
    endtask

    // Test cases
    logic [7:0] good [$];

    initial begin
        clk = 1'b0;
        rst = 1'b1;
        rx_data = 8'd0;
        rx_valid = 1'b0;
        writes = 0;
        reads = 0;
        for (int i = 0; i < 65536; i++) begin
            mem[i] = 32'd0;
        end
        #1;
        repeat (2) begin
            tick();
        end
        rst = 1'b0;

        //WRITES

        // a) normal: one word, every byte and both halves of the address are different
        build(1'b1, 7'h2C, 16'h1234, 16'd1, 32'h89ABCDEF, 32'd0);
        send();
        check("WRITE 1", 1'b1, 1, 0);
        check_mem("WRITE 1", 32'h1234, 1, 32'h89ABCDEF, 32'd0);

        // b) normal: a few words, and the ones next to them are left alone
        build(1'b1, 7'h01, 16'h0100, 16'd5, 32'h11112222, 32'h01010101);
        send();
        check("WRITE 2", 1'b1, 5, 0);
        check_mem("WRITE 2", 32'h0100, 5, 32'h11112222, 32'h01010101);
        check_mem("before", 32'h00FF, 1, 32'd0, 32'd0);
        check_mem("after", 32'h0105, 1, 32'd0, 32'd0);

        // c) edge: the biggest message
        build(1'b1, 7'h7F, 16'h2000, 16'(MSG_WORDS), 32'hC0000001, 32'h00012345);
        send();
        check("WRITE 3", 1'b1, MSG_WORDS, 0);
        check_mem("WRITE 3", 32'h2000, MSG_WORDS, 32'hC0000001, 32'h00012345);

        //READS

        // a) normal: one word and a few
        build(1'b0, 7'h2D, 16'h1234, 16'd1, 32'h89ABCDEF, 32'd0);
        send();
        check("READ 1", 1'b1, 0, 1);
        build(1'b0, 7'h02, 16'h0100, 16'd5, 32'h11112222, 32'h01010101);
        send();
        check("READ 2", 1'b1, 0, 5);

        // b) edge: the biggest message
        build(1'b0, 7'h00, 16'h2000, 16'(MSG_WORDS), 32'hC0000001, 32'h00012345);
        send();
        check("READ 3", 1'b1, 0, MSG_WORDS);

        // c) edge: 0 words only gets an answer, the PC uses it to see if anybody is there
        build(1'b0, 7'h33, 16'h0000, 16'd0, 32'd0, 32'd0);
        send();
        check("EMPTY 1", 1'b1, 0, 0);
        build(1'b1, 7'h33, 16'h0000, 16'd0, 32'd0, 32'd0);
        send();
        check("EMPTY 2", 1'b1, 0, 0);

        //BROKEN MESSAGES, no answer and nothing is written

        // a) edge: any single wrong bit
        build(1'b1, 7'h15, 16'h3000, 16'd2, 32'h5A5AA5A5, 32'h11111111);
        good = msg;
        for (int i = 0; i < 8 * good.size(); i++) begin
            msg = good;
            msg[i / 8][i % 8] = ~msg[i / 8][i % 8];
            send();
            repeat (GAP + 10) begin
                tick();
            end
        end
        check("BIT", 1'b0, 0, 0);

        // b) edge: any single lost byte
        for (int lost = 0; lost < good.size(); lost++) begin
            foreach (good[i]) begin
                if (i != lost) begin
                    send_byte(good[i]);
                end
            end
            repeat (GAP + 10) begin
                tick();
            end
        end
        check("LOST", 1'b0, 0, 0);

        // c) edge: after all of that the good one still works, its data has the A5 of a new message in it
        msg = good;
        send();
        check("GOOD", 1'b1, 2, 0);
        check_mem("GOOD", 32'h3000, 2, 32'h5A5AA5A5, 32'h11111111);

        // d) edge: other bytes in front of a message do not matter
        send_byte(8'h00);
        send_byte(8'h5A);
        send_byte(8'hFF);
        build(1'b0, 7'h16, 16'h3000, 16'd2, 32'h5A5AA5A5, 32'h11111111);
        send();
        check("NOISE", 1'b1, 0, 2);

        //TIME BETWEEN BYTES

        // a) edge: the PC can pause for almost as long as we wait
        build(1'b0, 7'h17, 16'h3000, 16'd2, 32'h5A5AA5A5, 32'h11111111);
        foreach (msg[i]) begin
            send_byte(msg[i]);
            repeat ((i == msg.size() - 1) ? 0 : GAP - BYTE_CLKS - 10) begin
                tick();
            end
        end
        check("PAUSE", 1'b1, 0, 2);

        //RESET

        // a) edge: reset in the middle of a message forgets it
        for (int i = 0; i < 8; i++) begin
            send_byte(good[i]);
        end
        rst = 1'b1;
        tick();
        rst = 1'b0;
        send();
        check("RST", 1'b1, 0, 2);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
