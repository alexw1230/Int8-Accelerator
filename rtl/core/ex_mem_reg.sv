`timescale 1ns / 1ps

//EX/MEM pipeline register
//nothing ahead of MEM ever stalls or gets thrown out here, so there is only reset
module ex_mem_reg import core_params_pkg::*, pipeline_consts_pkg::*;(
    input logic clk, rst,
    input logic [31:0] ex_instr,
    input logic [PC_W-1:0] ex_pc,
    input logic ex_valid, ex_is_mul, ex_is_load, ex_is_store, ex_write_en, ex_halt,
    input logic ex_fwd_acc, ex_fwd_store, ex_fwd_line,
    input logic [DADDR_W-1:0] ex_addr,
    input logic [127:0] ex_store_line,
    input logic [4:0] ex_dest_reg,
    input logic [127:0] ex_alu_result, ex_acc,
    input logic [127:0] ex_prod_int, ex_prod_outer,
    input logic [135:0] ex_prod_mid,
    input logic [255:0] ex_prod_dot,
    output logic [31:0] mem_instr,
    output logic [PC_W-1:0] mem_pc,
    output logic mem_valid, mem_is_mul, mem_is_load, mem_is_store, mem_write_en, mem_halt,
    output logic mem_fwd_acc, mem_fwd_store, mem_fwd_line,
    output logic [DADDR_W-1:0] mem_addr,
    output logic [127:0] mem_store_line,
    output logic [4:0] mem_dest_reg,
    output logic [127:0] mem_alu_result, mem_acc,
    output logic [127:0] mem_prod_int, mem_prod_outer,
    output logic [135:0] mem_prod_mid,
    output logic [255:0] mem_prod_dot
);
    //control
    always_ff @(posedge clk) begin
        if (rst) begin
            mem_instr <= NOP_INSTR;
            mem_valid <= 1'b0;
            mem_is_mul <= 1'b0;
            mem_is_load <= 1'b0;
            mem_is_store <= 1'b0;
            mem_fwd_acc <= 1'b0;
            mem_fwd_store <= 1'b0;
            mem_fwd_line <= 1'b0;
            mem_write_en <= 1'b0;
            mem_halt <= 1'b0;
        end else begin
            mem_instr <= ex_instr;
            mem_valid <= ex_valid;
            mem_is_mul <= ex_is_mul;
            mem_is_load <= ex_is_load;
            mem_is_store <= ex_is_store;
            mem_fwd_acc <= ex_fwd_acc;
            mem_fwd_store <= ex_fwd_store;
            mem_fwd_line <= ex_fwd_line;
            mem_write_en <= ex_write_en;
            mem_halt <= ex_halt;
        end
    end

    //data, no reset so the products can sit in the registers built into the DSPs
    always_ff @(posedge clk) begin
        mem_pc <= ex_pc;
        mem_alu_result <= ex_alu_result;
        mem_acc <= ex_acc;
        mem_addr <= ex_addr;
        mem_store_line <= ex_store_line;
        mem_prod_int <= ex_prod_int;
        mem_prod_outer <= ex_prod_outer;
        mem_prod_mid <= ex_prod_mid;
        mem_prod_dot <= ex_prod_dot;
        mem_dest_reg <= ex_dest_reg;
    end
endmodule
