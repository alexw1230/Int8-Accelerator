`timescale 1ns / 1ps

module uart_tx_tb import board_params_pkg::*;;
    localparam real BIT_NS = 10.0 * CLKS_PER_BIT; // length of a bit

    // DUT signals
    logic clk;
    logic rst;
    logic [7:0] data;
    logic valid;
    logic ready;
    logic tx;

    uart_tx dut (
        .clk(clk),
        .rst(rst),
        .data(data),
        .valid(valid),
        .ready(ready),
        .tx(tx)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //what the PC received since the last test, and how many bytes had a wrong start or stop bit
    logic [7:0] got [$];
    int broken = 0;

    //100 MHz
    always #5 clk = ~clk;

    //what the PC does, wait for the start bit and read every bit in its middle
    logic [7:0] pc_byte;

    always begin
        @(negedge tx);
        #(0.5 * BIT_NS);
        broken += int'(tx !== 1'b0);
        for (int i = 0; i < 8; i++) begin
            #(BIT_NS);
            pc_byte[i] = tx;
        end
        #(BIT_NS);
        broken += int'(tx !== 1'b1);
        got.push_back(pc_byte);
    end

    //hand over one byte, wait until it is taken
    task automatic send(input logic [7:0] value);
        data = value;
        valid = 1'b1;
        @(posedge clk);
        while (!ready) begin
            @(posedge clk);
        end
        #1;
        valid = 1'b0;
        data = ~value; // it is allowed to change now
    endtask

    //compare what the PC received since the last check
    task automatic check(input string name, input logic [7:0] exp [$]);
        logic ok;

        #(12.0 * BIT_NS);

        num_tests++;

        //check if res is correct
        ok = (got.size() == exp.size()) &&
             (broken == 0) &&
             (tx === 1'b1) && (ready === 1'b1); // finished
        for (int i = 0; ok && i < exp.size(); i++) begin
            ok = (got[i] === exp[i]);
        end

        if (ok) begin
            $display("PASS %-10s %0d bytes", name, got.size());
        end else begin
            num_errors++;
            $display("FAIL %-10s broken=%0d tx=%b ready=%b", name, broken, tx, ready);
            $display("    got %0d bytes: %p", got.size(), got);
            $display("    exp %0d bytes: %p", exp.size(), exp);
        end
        got.delete();
        broken = 0;
    endtask

    // Test cases
    logic [7:0] all [$];
    realtime start;

    initial begin
        clk = 1'b0;
        rst = 1'b1;
        valid = 1'b0;
        data = 8'd0;
        repeat (4) begin
            @(posedge clk);
        end
        #1;
        rst = 1'b0;

        for (int i = 0; i < 256; i++) begin
            all.push_back(8'(i));
        end

        //BYTES

        // a) normal: nothing to send, the line stays at 1
        check("BYTE 1", '{});

        // b) normal: one byte that is not the same backwards
        send(8'h35);
        check("BYTE 2", '{8'h35});

        // c) edge: all 0 and all 1
        send(8'h00);
        send(8'hFF);
        check("BYTE 3", '{8'h00, 8'hFF});

        // d) edge: every value, right behind each other
        foreach (all[i]) begin
            send(all[i]);
        end
        check("BYTE 4", all);

        //TIMING

        // a) edge: no time is lost between bytes, 10 bits each and at most 1 cycle more
        start = $realtime;
        repeat (11) begin
            send(8'h55);
        end
        num_tests++;
        if ($realtime - start >= 100.0 * BIT_NS && $realtime - start <= 100.0 * BIT_NS + 150.0) begin
            $display("PASS %-10s 10 bytes in %0.0f ns", "TIME 1", $realtime - start);
        end else begin
            num_errors++;
            $display("FAIL %-10s 10 bytes in %0.0f ns, exp %0.0f", "TIME 1", $realtime - start, 100.0 * BIT_NS);
        end
        #(12.0 * BIT_NS);
        got.delete();

        //RESET

        // a) edge: reset in the middle of a byte puts the line back to 1, and the next byte is fine
        send(8'h00);
        #(4.0 * BIT_NS);
        rst = 1'b1;
        @(posedge clk);
        #1;
        num_tests++;
        if (tx === 1'b1 && ready === 1'b1) begin
            $display("PASS %-10s tx=%b ready=%b", "RST 1", tx, ready);
        end else begin
            num_errors++;
            $display("FAIL %-10s tx=%b ready=%b", "RST 1", tx, ready);
        end
        rst = 1'b0;
        #(12.0 * BIT_NS);
        got.delete();
        broken = 0;
        send(8'hC9);
        check("RST 2", '{8'hC9});

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
