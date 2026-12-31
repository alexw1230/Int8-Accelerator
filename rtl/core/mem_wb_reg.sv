`timescale 1ns / 1ps

//MEM/WB pipeline register, drives the reg file write port and the forwards from WB
//write_en is already 0 for bubbles, NOP and $0, so WB has nothing left to decide
module mem_wb_reg import core_params_pkg::*, pipeline_consts_pkg::*;(
    input logic clk, rst,
    input logic [31:0] mem_instr,
    input logic [PC_W-1:0] mem_pc,
    input logic mem_valid, mem_write_en, mem_halt,
    input logic [4:0] mem_dest_reg,
    input logic [127:0] mem_result,
    output logic [31:0] wb_instr,
    output logic [PC_W-1:0] wb_pc,
    output logic wb_valid, wb_write_en, wb_halt,
    output logic [4:0] wb_dest_reg,
    output logic [127:0] wb_result
);
    //control
    always_ff @(posedge clk) begin
        if (rst) begin
            wb_instr <= NOP_INSTR;
            wb_valid <= 1'b0;
            wb_write_en <= 1'b0;
            wb_halt <= 1'b0;
        end else begin
            wb_instr <= mem_instr;
            wb_valid <= mem_valid;
            wb_write_en <= mem_write_en;
            wb_halt <= mem_halt;
        end
    end

    //data
    always_ff @(posedge clk) begin
        wb_pc <= mem_pc;
        wb_result <= mem_result;
        wb_dest_reg <= mem_dest_reg;
    end
endmodule
