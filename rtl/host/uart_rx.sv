`timescale 1ns / 1ps

//receives bytes from the PC, one start bit (0), 8 data bits with the lowest first, one stop bit (1)
//each bit is read in its middle, so the PC can be a few percent faster or slower than us
module uart_rx import board_params_pkg::*; #(parameter int CLKS = CLKS_PER_BIT)(
    input logic clk, rst,
    input logic rx,
    output logic [7:0] data,
    output logic valid // high for 1 cycle per byte
);
    localparam int CNT_W = $clog2(CLKS);

    //rx changes whenever the PC wants, two flip-flops make it safe to use with our clock
    (* ASYNC_REG = "TRUE" *) logic [1:0] sync;
    logic line, last; // last is the line one cycle ago

    logic busy;
    logic [3:0] pos; // 0 is the start bit, 1 to 8 are data, 9 is the stop bit
    logic [CNT_W-1:0] count; // cycles until the next bit is read

    assign line = sync[1];

    always_ff @(posedge clk) begin
        if (rst) begin
            sync <= 2'b11;
            last <= 1'b1;
        end else begin
            sync <= {sync[0], rx};
            last <= line;
        end
    end

    always_ff @(posedge clk) begin
        valid <= 1'b0;
        if (rst) begin
            busy <= 1'b0;
        end else if (~busy) begin
            //a byte starts when the line drops, half a bit later we are in the middle of the start bit
            //a line that is stuck at 0 (cable pulled) never drops, so it does not look like bytes
            busy <= last & ~line;
            pos <= 4'd0;
            count <= CNT_W'(CLKS / 2 - 1);
        end else if (count != '0) begin
            count <= count - 1'b1;
        end else begin
            count <= CNT_W'(CLKS - 1);
            pos <= pos + 4'd1;
            if (pos == 4'd0) begin
                busy <= ~line; // back to 1 already, that was only noise
            end else if (pos == 4'd9) begin
                busy <= 1'b0;
                valid <= line; // no stop bit, the byte is broken so drop it
            end else begin
                data <= {line, data[7:1]};
            end
        end
    end
endmodule
