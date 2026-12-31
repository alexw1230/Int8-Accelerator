`timescale 1ns / 1ps

//sends bytes to the PC, one start bit (0), 8 data bits with the lowest first, one stop bit (1)
//takes a byte when valid and ready are both high
module uart_tx import board_params_pkg::*; #(parameter int CLKS = CLKS_PER_BIT)(
    input logic clk, rst,
    input logic [7:0] data,
    input logic valid,
    output logic ready,
    output logic tx
);
    localparam int CNT_W = $clog2(CLKS);

    logic [9:0] shift; // bit 0 is on the line, 1s move in behind so the line rests at 1
    logic [3:0] left; // bits left to send
    logic [CNT_W-1:0] count; // cycles left of this bit

    assign ready = (left == 4'd0);
    assign tx = shift[0];

    always_ff @(posedge clk) begin
        if (rst) begin
            shift <= '1;
            left <= 4'd0;
        end else if (ready) begin
            count <= CNT_W'(CLKS - 1);
            if (valid) begin
                shift <= {1'b1, data, 1'b0};
                left <= 4'd10;
            end
        end else if (count != '0) begin
            count <= count - 1'b1;
        end else begin
            count <= CNT_W'(CLKS - 1);
            shift <= {1'b1, shift[9:1]};
            left <= left - 4'd1;
        end
    end
endmodule
