`timescale 1ns / 1ps

//top level
//IF -> IF/ID -> ID -> ID/EX -> EX -> EX/MEM -> MEM -> MEM/WB -> WB
//instances and wires only
//load the program and the data through the load ports while rst or halted is on, data_read_line is the line at data_load_addr
//keep rst on for at least 32 edges before a program
module mm_core import core_params_pkg::*;(
    input logic clk, rst,
    input logic load_en,
    input logic [PC_W-1:0] load_addr,
    input logic [31:0] load_instr,
    input logic data_load_en,
    input logic [DADDR_W-1:0] data_load_addr,
    input logic [127:0] data_load_line,
    output logic [127:0] data_read_line,
    output logic halted,
    output logic [31:0] cycles, retired, stalls, branches, mispredicts
);
    //CONTROL
    logic host_on;
    logic stall;
    logic redirect;
    logic [PC_W-1:0] redirect_pc;

    //IF
    logic [PC_W-1:0] if_pc;
    logic if_valid, if_pred, halting;

    //ID
    logic [31:0] id_instr;
    logic [PC_W-1:0] id_pc;
    logic id_valid, id_pred;
    logic [4:0] id_rs1_addr, id_rs2_addr, id_rs3_addr;
    logic id_uses_rs1, id_uses_rs2, id_uses_rs3;
    logic [127:0] id_rs1_data, id_rs2_data, id_rs3_data;
    logic id_rs1_byp, id_rs2_byp, id_rs3_byp;
    logic id_is_mul, id_rs1_late, id_write_en, id_halt;
    logic id_is_load, id_is_store, id_is_addi, id_is_rdcnt, id_is_branch;
    logic [14:0] id_imm;
    logic [4:0] id_dest_reg;
    logic id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem;
    logic id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb;
    logic id_fwd_acc, id_fwd_store;

    //EX
    logic [31:0] ex_instr;
    logic [PC_W-1:0] ex_pc, ex_target;
    logic ex_valid, ex_pred, ex_taken;
    logic [127:0] ex_rs1_data, ex_rs2_data, ex_rs3_data;
    logic ex_fwd_rs1_mem, ex_fwd_rs2_mem, ex_fwd_rs3_mem;
    logic ex_fwd_rs1_wb, ex_fwd_rs2_wb, ex_fwd_rs3_wb;
    logic ex_fwd_acc, ex_fwd_store, ex_fwd_line;
    logic ex_is_mul, ex_write_en, ex_halt;
    logic ex_is_load, ex_is_store, ex_is_addi, ex_is_rdcnt, ex_is_branch;
    logic [14:0] ex_imm;
    logic [4:0] ex_dest_reg;
    logic [127:0] ex_alu_result, ex_acc;
    logic [127:0] ex_prod_int, ex_prod_outer;
    logic [135:0] ex_prod_mid;
    logic [255:0] ex_prod_dot;
    logic [DADDR_W-1:0] ex_addr;
    logic [127:0] ex_store_line;

    //MEM
    logic [31:0] mem_instr;
    logic [PC_W-1:0] mem_pc;
    logic mem_valid, mem_is_mul, mem_is_load, mem_is_store, mem_write_en, mem_halt;
    logic mem_fwd_acc, mem_fwd_store, mem_fwd_line;
    logic [4:0] mem_dest_reg;
    logic [127:0] mem_alu_result, mem_acc;
    logic [127:0] mem_prod_int, mem_prod_outer;
    logic [135:0] mem_prod_mid;
    logic [255:0] mem_prod_dot;
    logic [DADDR_W-1:0] mem_addr;
    logic [127:0] mem_store_line;
    logic [127:0] mem_result;

    //WB
    logic [31:0] wb_instr;
    logic [PC_W-1:0] wb_pc;
    logic wb_valid, wb_write_en, wb_halt;
    logic [4:0] wb_dest_reg;
    logic [127:0] wb_result;

    assign host_on = rst || halted;

    //IF + IF/ID
    if_stage u_if (
        .clk(clk), .rst(rst),
        .stall(stall), .redirect(redirect), .redirect_pc(redirect_pc), .id_halt(id_halt),
        .ex_is_branch(ex_is_branch), .ex_taken(ex_taken), .ex_pc(ex_pc), .ex_target(ex_target),
        .load_en(load_en), .load_addr(load_addr), .load_instr(load_instr),
        .if_pc(if_pc), .if_valid(if_valid), .if_pred(if_pred), .halting(halting),
        .id_instr(id_instr)
    );

    if_id_reg u_if_id (
        .clk(clk), .rst(rst),
        .stall(stall),
        .if_pc(if_pc), .if_valid(if_valid), .if_pred(if_pred),
        .id_pc(id_pc), .id_valid(id_valid), .id_pred(id_pred)
    );

    //ID + ID/EX
    id_stage u_id (
        .clk(clk), .rst(rst),
        .id_instr(id_instr), .id_valid(id_valid),
        .wb_wr_en(wb_write_en), .wb_wr_addr(wb_dest_reg), .wb_wr_data(wb_result),
        .id_rs1_addr(id_rs1_addr), .id_rs2_addr(id_rs2_addr), .id_rs3_addr(id_rs3_addr),
        .id_uses_rs1(id_uses_rs1), .id_uses_rs2(id_uses_rs2), .id_uses_rs3(id_uses_rs3),
        .id_rs1_data(id_rs1_data), .id_rs2_data(id_rs2_data), .id_rs3_data(id_rs3_data),
        .id_rs1_byp(id_rs1_byp), .id_rs2_byp(id_rs2_byp), .id_rs3_byp(id_rs3_byp),
        .id_is_mul(id_is_mul), .id_rs1_late(id_rs1_late),
        .id_is_load(id_is_load), .id_is_store(id_is_store), .id_is_addi(id_is_addi), .id_is_rdcnt(id_is_rdcnt),
        .id_is_branch(id_is_branch), .id_imm(id_imm), .id_write_en(id_write_en),
        .id_dest_reg(id_dest_reg), .id_halt(id_halt)
    );

    hazard_unit u_hazard (
        .id_rs1_addr(id_rs1_addr), .id_rs2_addr(id_rs2_addr), .id_rs3_addr(id_rs3_addr),
        .id_uses_rs1(id_uses_rs1), .id_uses_rs2(id_uses_rs2), .id_uses_rs3(id_uses_rs3),
        .id_rs1_late(id_rs1_late), .id_is_store(id_is_store),
        .ex_write_en(ex_write_en), .ex_is_mul(ex_is_mul), .ex_is_load(ex_is_load), .ex_dest_reg(ex_dest_reg),
        .mem_write_en(mem_write_en), .mem_dest_reg(mem_dest_reg),
        .id_fwd_rs1_mem(id_fwd_rs1_mem), .id_fwd_rs2_mem(id_fwd_rs2_mem), .id_fwd_rs3_mem(id_fwd_rs3_mem),
        .id_fwd_rs1_wb(id_fwd_rs1_wb), .id_fwd_rs2_wb(id_fwd_rs2_wb), .id_fwd_rs3_wb(id_fwd_rs3_wb),
        .id_fwd_acc(id_fwd_acc), .id_fwd_store(id_fwd_store), .stall(stall)
    );

    id_ex_reg u_id_ex (
        .clk(clk), .rst(rst),
        .stall(stall), .redirect(redirect),
        .id_instr(id_instr), .id_pc(id_pc), .id_valid(id_valid),
        .id_rs1_data(id_rs1_data), .id_rs2_data(id_rs2_data), .id_rs3_data(id_rs3_data),
        .id_fwd_rs1_mem(id_fwd_rs1_mem), .id_fwd_rs2_mem(id_fwd_rs2_mem), .id_fwd_rs3_mem(id_fwd_rs3_mem),
        .id_fwd_rs1_wb(id_fwd_rs1_wb), .id_fwd_rs2_wb(id_fwd_rs2_wb), .id_fwd_rs3_wb(id_fwd_rs3_wb),
        .id_fwd_acc(id_fwd_acc), .id_fwd_store(id_fwd_store),
        .id_is_mul(id_is_mul), .id_is_load(id_is_load), .id_is_store(id_is_store),
        .id_is_addi(id_is_addi), .id_is_rdcnt(id_is_rdcnt), .id_is_branch(id_is_branch), .id_pred(id_pred), .id_imm(id_imm),
        .id_write_en(id_write_en), .id_halt(id_halt), .id_dest_reg(id_dest_reg),
        .ex_instr(ex_instr), .ex_pc(ex_pc), .ex_valid(ex_valid),
        .ex_rs1_data(ex_rs1_data), .ex_rs2_data(ex_rs2_data), .ex_rs3_data(ex_rs3_data),
        .ex_fwd_rs1_mem(ex_fwd_rs1_mem), .ex_fwd_rs2_mem(ex_fwd_rs2_mem), .ex_fwd_rs3_mem(ex_fwd_rs3_mem),
        .ex_fwd_rs1_wb(ex_fwd_rs1_wb), .ex_fwd_rs2_wb(ex_fwd_rs2_wb), .ex_fwd_rs3_wb(ex_fwd_rs3_wb),
        .ex_fwd_acc(ex_fwd_acc), .ex_fwd_store(ex_fwd_store),
        .ex_is_mul(ex_is_mul), .ex_is_load(ex_is_load), .ex_is_store(ex_is_store),
        .ex_is_addi(ex_is_addi), .ex_is_rdcnt(ex_is_rdcnt), .ex_is_branch(ex_is_branch), .ex_pred(ex_pred), .ex_imm(ex_imm),
        .ex_write_en(ex_write_en), .ex_halt(ex_halt), .ex_dest_reg(ex_dest_reg)
    );

    //EX + EX/MEM
    ex_stage u_ex (
        .ex_instr(ex_instr), .ex_pc(ex_pc),
        .ex_rs1_data(ex_rs1_data), .ex_rs2_data(ex_rs2_data), .ex_rs3_data(ex_rs3_data),
        .ex_fwd_rs1_mem(ex_fwd_rs1_mem), .ex_fwd_rs2_mem(ex_fwd_rs2_mem), .ex_fwd_rs3_mem(ex_fwd_rs3_mem),
        .ex_fwd_rs1_wb(ex_fwd_rs1_wb), .ex_fwd_rs2_wb(ex_fwd_rs2_wb), .ex_fwd_rs3_wb(ex_fwd_rs3_wb),
        .mem_alu_result(mem_alu_result), .wb_result(wb_result),
        .ex_is_load(ex_is_load), .ex_is_addi(ex_is_addi), .ex_is_rdcnt(ex_is_rdcnt), .ex_is_branch(ex_is_branch),
        .ex_pred(ex_pred), .ex_imm(ex_imm),
        .mem_is_store(mem_is_store), .mem_addr(mem_addr),
        .cycles(cycles), .retired(retired), .stalls(stalls), .branches(branches), .mispredicts(mispredicts),
        .ex_taken(ex_taken), .ex_target(ex_target), .redirect(redirect), .redirect_pc(redirect_pc),
        .ex_alu_result(ex_alu_result), .ex_addr(ex_addr), .ex_store_line(ex_store_line), .ex_fwd_line(ex_fwd_line),
        .ex_acc(ex_acc),
        .ex_prod_int(ex_prod_int), .ex_prod_outer(ex_prod_outer), .ex_prod_mid(ex_prod_mid),
        .ex_prod_dot(ex_prod_dot)
    );

    ex_mem_reg u_ex_mem (
        .clk(clk), .rst(rst),
        .ex_instr(ex_instr), .ex_pc(ex_pc), .ex_valid(ex_valid),
        .ex_is_mul(ex_is_mul), .ex_is_load(ex_is_load), .ex_is_store(ex_is_store),
        .ex_write_en(ex_write_en), .ex_halt(ex_halt),
        .ex_fwd_acc(ex_fwd_acc), .ex_fwd_store(ex_fwd_store), .ex_fwd_line(ex_fwd_line),
        .ex_addr(ex_addr), .ex_store_line(ex_store_line),
        .ex_dest_reg(ex_dest_reg),
        .ex_alu_result(ex_alu_result), .ex_acc(ex_acc),
        .ex_prod_int(ex_prod_int), .ex_prod_outer(ex_prod_outer), .ex_prod_mid(ex_prod_mid),
        .ex_prod_dot(ex_prod_dot),
        .mem_instr(mem_instr), .mem_pc(mem_pc), .mem_valid(mem_valid),
        .mem_is_mul(mem_is_mul), .mem_is_load(mem_is_load), .mem_is_store(mem_is_store),
        .mem_write_en(mem_write_en), .mem_halt(mem_halt),
        .mem_fwd_acc(mem_fwd_acc), .mem_fwd_store(mem_fwd_store), .mem_fwd_line(mem_fwd_line),
        .mem_addr(mem_addr), .mem_store_line(mem_store_line),
        .mem_dest_reg(mem_dest_reg),
        .mem_alu_result(mem_alu_result), .mem_acc(mem_acc),
        .mem_prod_int(mem_prod_int), .mem_prod_outer(mem_prod_outer), .mem_prod_mid(mem_prod_mid),
        .mem_prod_dot(mem_prod_dot)
    );

    //MEM + MEM/WB, the MEM/WB outputs go straight to the reg file write port in ID
    mem_stage u_mem (
        .clk(clk),
        .ex_addr(ex_addr),
        .mem_instr(mem_instr), .mem_is_mul(mem_is_mul), .mem_is_load(mem_is_load), .mem_is_store(mem_is_store),
        .mem_fwd_acc(mem_fwd_acc), .mem_fwd_store(mem_fwd_store), .mem_fwd_line(mem_fwd_line),
        .mem_alu_result(mem_alu_result), .mem_acc(mem_acc),
        .mem_prod_int(mem_prod_int), .mem_prod_outer(mem_prod_outer), .mem_prod_mid(mem_prod_mid),
        .mem_prod_dot(mem_prod_dot),
        .mem_addr(mem_addr), .mem_store_line(mem_store_line),
        .wb_result(wb_result),
        .host_on(host_on),
        .data_load_en(data_load_en), .data_load_addr(data_load_addr), .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .mem_result(mem_result)
    );

    mem_wb_reg u_mem_wb (
        .clk(clk), .rst(rst),
        .mem_instr(mem_instr), .mem_pc(mem_pc), .mem_valid(mem_valid),
        .mem_write_en(mem_write_en), .mem_halt(mem_halt), .mem_dest_reg(mem_dest_reg),
        .mem_result(mem_result),
        .wb_instr(wb_instr), .wb_pc(wb_pc), .wb_valid(wb_valid),
        .wb_write_en(wb_write_en), .wb_halt(wb_halt), .wb_dest_reg(wb_dest_reg),
        .wb_result(wb_result)
    );

    //COUNTERS, every redirect is a mispredict
    perf_counters u_perf (
        .clk(clk), .rst(rst),
        .wb_valid(wb_valid), .wb_halt(wb_halt), .stall(stall),
        .ex_branch(ex_is_branch), .ex_mispredict(redirect),
        .halted(halted), .cycles(cycles), .retired(retired), .stalls(stalls),
        .branches(branches), .mispredicts(mispredicts)
    );
endmodule
