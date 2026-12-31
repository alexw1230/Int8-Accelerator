`timescale 1ns / 1ps

module board_top_tb import board_params_pkg::*;;
    localparam real BIT_NS = 1.0e9 / BAUD; // the real speed

    // DUT signals
    logic clk_in; // 125 MHz
    logic clk_in_100; // 100 MHz
    logic btn_rst;
    logic uart_rx_in;
    logic uart_tx_out;
    logic led_alive, led_running, led_done;

    board_top #(.BOARD_CLK_HZ(125_000_000), .BLINK_W(10)) dut (
        .clk_in(clk_in),
        .btn_rst(btn_rst),
        .uart_rx_in(uart_rx_in),
        .uart_tx_out(uart_tx_out),
        .led_alive(led_alive),
        .led_running(led_running),
        .led_done(led_done)
    );

    //the clock of the boards with 100 MHz
    logic clk_100, rst_100;

    clock_gen #(.BOARD_CLK_HZ(100_000_000)) dut_100 (
        .clk_in(clk_in_100),
        .btn_rst(1'b0),
        .clk(clk_100),
        .rst(rst_100)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    initial clk_in = 1'b0;
    always #4 clk_in = ~clk_in;
    initial clk_in_100 = 1'b0;
    always #5 clk_in_100 = ~clk_in_100;

    int blinks = 0;
    always @(posedge led_alive) begin
        blinks++;
    end

    //what the PC does, wait for the start bit and read every bit in its middle
    logic [63:0] answer = '0; // the last 8 bytes
    int bytes = 0;
    logic [7:0] pc_byte;

    always begin
        @(negedge uart_tx_out);
        #(0.5 * BIT_NS);
        for (int i = 0; i < 8; i++) begin
            #(BIT_NS);
            pc_byte[i] = uart_tx_out;
        end
        #(BIT_NS);
        answer = {answer[55:0], pc_byte};
        bytes++;
    end

    //one message, the first byte is on the left
    task automatic send(input logic [63:0] msg);
        logic [9:0] bits;

        answer = '0;
        bytes = 0;
        for (int k = 7; k >= 0; k--) begin
            bits = {1'b1, msg[8*k +: 8], 1'b0};
            for (int i = 0; i < 10; i++) begin
                uart_rx_in = bits[i];
                #(BIT_NS);
            end
        end
        #(100.0 * BIT_NS); // long enough for the answer
    endtask

    task automatic check(input string name, input logic ok, input logic [63:0] got, input logic [63:0] exp);
        num_tests++;
        if (ok) begin
            $display("PASS %-8s %h", name, got);
        end else begin
            num_errors++;
            $display("FAIL %-8s got %h exp %h", name, got, exp);
        end
    endtask

    //read the sizes, {1024 lines, 1024 instructions}
    localparam logic [63:0] ASK = 64'hA501_0680_0100_94AF;
    localparam logic [63:0] SIZES = 64'h5A01_0004_0004_2719;

    //safety measure, all of it takes about 0.7 ms
    initial begin
        #(3000.0 * BIT_NS);
        $fatal(1, "Still not done, no clock or stuck in reset");
    end

    // Test cases
    realtime start;

    initial begin
        btn_rst = 1'b0;
        uart_rx_in = 1'b1;

        //CLOCK

        // a) normal: 100 MHz out of 125 MHz, 1000 cycles are 10 us
        wait (dut.rst === 1'b0);
        @(posedge dut.clk);
        start = $realtime;
        repeat (1000) begin
            @(posedge dut.clk);
        end
        check("CLK 125", $realtime - start > 9990.0 && $realtime - start < 10010.0, 64'($rtoi($realtime - start)), 64'd10000);

        // b) normal: and out of 100 MHz
        wait (rst_100 === 1'b0);
        @(posedge clk_100);
        start = $realtime;
        repeat (1000) begin
            @(posedge clk_100);
        end
        check("CLK 100", $realtime - start > 9990.0 && $realtime - start < 10010.0, 64'($rtoi($realtime - start)), 64'd10000);

        //SERIAL PORT, at its real speed

        // a) normal: the board answers
        send(ASK);
        check("SIZES", answer === SIZES && bytes == 8, answer, SIZES);

        // b) normal: nothing is running, and the first LED blinks
        check("LEDS", led_running === 1'b0 && led_done === 1'b0 && blinks > 10, {62'd0, led_running, led_done}, 64'd0);

        //BUTTON

        // a) edge: no answer while it is pressed
        btn_rst = 1'b1;
        send(ASK);
        check("BTN 1", bytes == 0, 64'(bytes), 64'd0);

        // b) normal: and everything works again after
        btn_rst = 1'b0;
        #(10.0 * BIT_NS);
        send(ASK);
        check("BTN 2", answer === SIZES && bytes == 8, answer, SIZES);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
