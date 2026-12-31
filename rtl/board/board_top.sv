`timescale 1ns / 1ps

//top level for the FPGA, the pins are in the .xdc file of the board
//only the clock is different from board to board, the build script sets BOARD_CLK_HZ
module board_top import board_params_pkg::*; #(
    parameter int BOARD_CLK_HZ = 125_000_000,
    parameter int BLINK_W = 27 // about 1 blink every 1.3 s at 100 MHz
)(
    input logic clk_in,
    input logic btn_rst,
    input logic uart_rx_in,
    output logic uart_tx_out,
    output logic led_alive, // blinks when the clock works
    output logic led_running,
    output logic led_done
);
    logic clk, rst;
    logic [BLINK_W-1:0] blink;

    clock_gen #(.BOARD_CLK_HZ(BOARD_CLK_HZ)) u_clock (
        .clk_in(clk_in), .btn_rst(btn_rst),
        .clk(clk), .rst(rst)
    );

    mm_system u_system (
        .clk(clk), .rst(rst),
        .rx(uart_rx_in), .tx(uart_tx_out),
        .running(led_running), .done(led_done)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            blink <= '0;
        end else begin
            blink <= blink + 1'b1;
        end
    end

    assign led_alive = blink[BLINK_W-1];
endmodule
