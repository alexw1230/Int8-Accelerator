`timescale 1ns / 1ps

//clock and serial speed, only the serial port and the board top level use these
package board_params_pkg;
    localparam int CLK_HZ = 100_000_000;
    localparam int BAUD = 1_000_000; // bits per second, has to match the PC

    localparam int CLKS_PER_BIT = CLK_HZ / BAUD;
endpackage
