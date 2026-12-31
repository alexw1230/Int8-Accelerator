`timescale 1ns / 1ps

//makes our clock out of the one on the board, and the reset
module clock_gen import board_params_pkg::*; #(parameter int BOARD_CLK_HZ = 125_000_000)(
    input logic clk_in,
    input logic btn_rst,
    output logic clk, rst
);
    //the MMCM first goes up to this and then back down, it has to be between 600 MHz and 1.2 GHz
    localparam real VCO_HZ = 1.0e9;

    logic feedback, clk_mmcm, locked;
    (* ASYNC_REG = "TRUE" *) logic [3:0] sync = '1;

    MMCME2_BASE #(
        .CLKIN1_PERIOD(1.0e9 / BOARD_CLK_HZ), // ns
        .CLKFBOUT_MULT_F(VCO_HZ / BOARD_CLK_HZ),
        .CLKOUT0_DIVIDE_F(VCO_HZ / CLK_HZ)
    ) u_mmcm (
        .CLKIN1(clk_in), .CLKFBIN(feedback), .CLKFBOUT(feedback),
        .CLKOUT0(clk_mmcm), .LOCKED(locked),
        .PWRDWN(1'b0), .RST(1'b0)
    );

    BUFG u_bufg (.I(clk_mmcm), .O(clk));

    //reset until the clock is steady, and while the button is pressed
    //the button changes whenever it wants, so it goes through flip-flops first
    always_ff @(posedge clk or negedge locked) begin
        if (~locked) begin
            sync <= '1;
        end else begin
            sync <= {sync[2:0], btn_rst};
        end
    end

    assign rst = sync[3];
endmodule
