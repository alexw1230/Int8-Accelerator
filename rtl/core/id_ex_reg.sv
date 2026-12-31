`timescale 1ns / 1ps

//ID/EX pipeline register
//a stall or a taken branch puts a bubble in EX
module id_ex_reg import core_params_pkg::*, pipeline_consts_pkg::*;(
    input logic clk, rst,
    input logic stall,
    input logic redirect,
    input logic [31:0] id_instr,
    input logic [PC_W-1:0] id_pc,
    input logic id_valid,
    input logic [127:0] id_rs1_data, id_rs2_data, id_rs3_data,
    input logic id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem,
    input logic id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb,
    input logic id_fwd_acc, id_fwd_store,
    input logic id_is_mul, id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch,
    input logic id_pred,
    input logic [14:0] id_imm,
    input logic id_write_en, id_halt,
    input logic [4:0] id_dest_reg,
    output logic [31:0] ex_instr,
    output logic [PC_W-1:0] ex_pc,
    output logic ex_valid,
    output logic [127:0] ex_rs1_data, ex_rs2_data, ex_rs3_data,
    output logic ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem,
    output logic ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb,
    output logic ex_fwd_acc, ex_fwd_store,
    output logic ex_is_mul, ex_is_load, ex_is_store, ex_is_addi, ex_is_rdcnt, ex_is_branch,
    output logic ex_pred, // fetch went to the branch target
    output logic [14:0] ex_imm,
    output logic ex_write_en, ex_halt,
    output logic [4:0] ex_dest_reg
);
    //control, all off in a bubble
    always_ff @(posedge clk) begin
        if (rst || redirect || stall) begin
            ex_instr <= NOP_INSTR;
            ex_valid <= 1'b0;
            ex_fwd_rs1_mem <= 1'b0;
            ex_fwd_rs2_mem <= 1'b0;
            ex_fwd_rs3_mem <= 1'b0;
            ex_fwd_rs1_wb <= 1'b0;
            ex_fwd_rs2_wb <= 1'b0;
            ex_fwd_rs3_wb <= 1'b0;
            ex_fwd_acc <= 1'b0;
            ex_fwd_store <= 1'b0;
            ex_is_mul <= 1'b0;
            ex_is_load <= 1'b0;
            ex_is_store <= 1'b0;
            ex_is_addi <= 1'b0;
            ex_is_rdcnt <= 1'b0;
            ex_is_branch <= 1'b0;
            ex_pred <= 1'b0;
            ex_write_en <= 1'b0;
            ex_halt <= 1'b0;
        end else begin
            ex_instr <= id_instr;
            ex_valid <= id_valid;
            ex_fwd_rs1_mem <= id_fwd_rs1_mem;
            ex_fwd_rs2_mem <= id_fwd_rs2_mem;
            ex_fwd_rs3_mem <= id_fwd_rs3_mem;
            ex_fwd_rs1_wb <= id_fwd_rs1_wb;
            ex_fwd_rs2_wb <= id_fwd_rs2_wb;
            ex_fwd_rs3_wb <= id_fwd_rs3_wb;
            ex_fwd_acc <= id_fwd_acc;
            ex_fwd_store <= id_fwd_store;
            ex_is_mul <= id_is_mul;
            ex_is_load <= id_is_load;
            ex_is_store <= id_is_store;
            ex_is_addi <= id_is_addi;
            ex_is_rdcnt <= id_is_rdcnt;
            ex_is_branch <= id_is_branch;
            ex_pred <= id_pred;
            ex_write_en <= id_write_en;
            ex_halt <= id_halt;
        end
    end

    //data, does not matter in a bubble so it needs no reset
    always_ff @(posedge clk) begin
        ex_pc <= id_pc;
        ex_rs1_data <= id_rs1_data;
        ex_rs2_data <= id_rs2_data;
        ex_rs3_data <= id_rs3_data;
        ex_imm <= id_imm;
        ex_dest_reg <= id_dest_reg;
    end
endmodule
