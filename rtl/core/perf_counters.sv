`timescale 1ns / 1ps

//halted and the performance counters, everything stops counting once halted
//check for every program: cycles = retired + stalls + mispredicts + 4
module perf_counters(
    input logic clk, rst,
    input logic wb_valid, wb_halt,
    input logic stall,
    input logic ex_branch, ex_mispredict,
    output logic halted,
    output logic [31:0] cycles,
    output logic [31:0] retired, // NOP and HALT count, bubbles do not
    output logic [31:0] stalls,
    output logic [31:0] branches,
    output logic [31:0] mispredicts
);
    //HALT in WB means everything before it is finished
    always_ff @(posedge clk) begin
        if (rst) begin
            halted <= 1'b0;
        end else if (wb_halt) begin
            halted <= 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            cycles <= 32'd0;
            retired <= 32'd0;
            stalls <= 32'd0;
            branches <= 32'd0;
            mispredicts <= 32'd0;
        end else if (~halted) begin
            cycles <= cycles + 32'd1;
            retired <= retired + 32'(wb_valid);
            stalls <= stalls + 32'(stall);
            branches <= branches + 32'(ex_branch);
            mispredicts <= mispredicts + 32'(ex_mispredict);
        end
    end
endmodule
