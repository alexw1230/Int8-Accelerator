`timescale 1ns / 1ps

module uart_rx_tb import board_params_pkg::*;;
    localparam int FAST = 25; // 4 Mbaud, to know how far the speed can go up
    localparam real BIT_NS = 10.0 * CLKS_PER_BIT; // length of a bit at the normal speed
    localparam real FAST_NS = 10.0 * FAST;

    // DUT signals
    logic clk;
    logic rst;
    logic rx, rx_fast;
    logic [7:0] data, data_fast;
    logic valid, valid_fast;

    uart_rx dut (
        .clk(clk),
        .rst(rst),
        .rx(rx),
        .data(data),
        .valid(valid)
    );

    uart_rx #(.CLKS(FAST)) dut_fast (
        .clk(clk),
        .rst(rst),
        .rx(rx_fast),
        .data(data_fast),
        .valid(valid_fast)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //everything that was received since the last test
    logic [7:0] got [$];

    //100 MHz
    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (valid) begin
            got.push_back(data);
        end
        if (valid_fast) begin
            got.push_back(data_fast);
        end
    end

    //what the PC does, bit_ns is how long its bits really are
    task automatic send(input logic [7:0] value, input logic stop, input real bit_ns, input logic fast);
        logic [9:0] bits;

        bits = {stop, value, 1'b0};
        for (int i = 0; i < 10; i++) begin
            if (fast) begin
                rx_fast = bits[i];
            end else begin
                rx = bits[i];
            end
            #(bit_ns);
        end
    endtask

    //compare what came in since the last check
    task automatic check(input string name, input logic [7:0] exp [$]);
        logic ok;

        rx = 1'b1;
        rx_fast = 1'b1;
        #(2.0 * BIT_NS);

        num_tests++;

        //check if res is correct
        ok = (got.size() == exp.size());
        for (int i = 0; ok && i < exp.size(); i++) begin
            ok = (got[i] === exp[i]);
        end

        if (ok) begin
            $display("PASS %-10s %0d bytes", name, got.size());
        end else begin
            num_errors++;
            $display("FAIL %-10s", name);
            $display("    got %0d bytes: %p", got.size(), got);
            $display("    exp %0d bytes: %p", exp.size(), exp);
        end
        got.delete();
    endtask

    // Test cases
    logic [7:0] all [$];

    initial begin
        clk = 1'b0;
        rst = 1'b1;
        rx = 1'b1;
        rx_fast = 1'b1;
        repeat (4) begin
            @(posedge clk);
        end
        #1;
        rst = 1'b0;

        for (int i = 0; i < 256; i++) begin
            all.push_back(8'(i));
        end

        //BYTES

        // a) normal: nothing on the line, nothing received
        #(5.0 * BIT_NS);
        check("BYTE 1", '{});

        // b) normal: one byte that is not the same backwards
        send(8'h35, 1'b1, BIT_NS, 1'b0);
        check("BYTE 2", '{8'h35});

        // c) edge: all 0 looks like a long start bit, all 1 like an empty line
        send(8'h00, 1'b1, BIT_NS, 1'b0);
        send(8'hFF, 1'b1, BIT_NS, 1'b0);
        check("BYTE 3", '{8'h00, 8'hFF});

        // d) edge: every value, right behind each other
        foreach (all[i]) begin
            send(all[i], 1'b1, BIT_NS, 1'b0);
        end
        check("BYTE 4", all);

        //SPEED, the clock of the PC is never exactly ours

        // a) edge: bits 3% too long
        foreach (all[i]) begin
            send(all[i], 1'b1, BIT_NS * 1.03, 1'b0);
        end
        check("SPEED 1", all);

        // b) edge: bits 3% too short
        foreach (all[i]) begin
            send(all[i], 1'b1, BIT_NS * 0.97, 1'b0);
        end
        check("SPEED 2", all);

        // c) edge: the same at 4 Mbaud
        foreach (all[i]) begin
            send(all[i], 1'b1, FAST_NS * 1.03, 1'b1);
        end
        check("SPEED 3", all);
        foreach (all[i]) begin
            send(all[i], 1'b1, FAST_NS * 0.97, 1'b1);
        end
        check("SPEED 4", all);

        //BROKEN BYTES

        // a) edge: the line drops for less than half a bit, that is only noise
        rx = 1'b0;
        #(0.3 * BIT_NS);
        rx = 1'b1;
        #(12.0 * BIT_NS);
        check("BAD 1", '{});

        // b) edge: no stop bit, the byte is dropped and the next one is fine
        send(8'hA7, 1'b0, BIT_NS, 1'b0);
        rx = 1'b1;
        #(2.0 * BIT_NS);
        send(8'h5C, 1'b1, BIT_NS, 1'b0);
        check("BAD 2", '{8'h5C});

        // c) edge: the line stuck at 0 (cable pulled) gives no bytes, and it works again after
        rx = 1'b0;
        #(35.0 * BIT_NS);
        rx = 1'b1;
        #(12.0 * BIT_NS);
        send(8'h81, 1'b1, BIT_NS, 1'b0);
        check("BAD 3", '{8'h81});

        // d) edge: reset in the middle of a byte forgets it
        rx = 1'b0;
        #(4.0 * BIT_NS);
        rst = 1'b1;
        rx = 1'b1;
        #(1.0 * BIT_NS);
        rst = 1'b0;
        #(12.0 * BIT_NS);
        send(8'h3E, 1'b1, BIT_NS, 1'b0);
        check("BAD 4", '{8'h3E});

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
