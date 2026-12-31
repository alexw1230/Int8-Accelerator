`timescale 1ns / 1ps

//IF/ID pipeline register, pc, valid and the prediction only since imem holds the instruction
//valid 0 is a bubble, id_instr means nothing then
//a wrong prediction needs no flush here, what comes in is already the right instruction
module if_id_reg import core_params_pkg::*;(
    input logic clk, rst,
    input logic stall,
    input logic [PC_W-1:0] if_pc,
    input logic if_valid, if_pred,
    output logic [PC_W-1:0] id_pc,
    output logic id_valid, id_pred
);
    always_ff @(posedge clk) begin
        if (rst) begin
            id_pc <= '0;
            id_valid <= 1'b0;
            id_pred <= 1'b0;
        end else if (~stall) begin
            id_pc <= if_pc;
            id_valid <= if_valid;
            id_pred <= if_pred;
        end
    end
endmodule
