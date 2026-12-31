`timescale 1ns / 1ps

//finish the multiplies, and the data memory
//a load gives its address in EX, so the line comes out of dmem here
module mem_stage import core_params_pkg::*;(
    input logic clk,
    input logic [DADDR_W-1:0] ex_addr,
    input logic [31:0] mem_instr,
    input logic mem_is_mul, mem_is_load, mem_is_store,
    input logic mem_fwd_acc, mem_fwd_store, mem_fwd_line,
    input logic [127:0] mem_alu_result, mem_acc,
    input logic [127:0] mem_prod_int, mem_prod_outer,
    input logic [135:0] mem_prod_mid,
    input logic [255:0] mem_prod_dot,
    input logic [DADDR_W-1:0] mem_addr,
    input logic [127:0] mem_store_line,
    input logic [127:0] wb_result,
    //the PC uses the write port of the memory while the core is stopped, for reads as well
    input logic host_on,
    input logic data_load_en,
    input logic [DADDR_W-1:0] data_load_addr,
    input logic [127:0] data_load_line,
    output logic [127:0] data_read_line,
    output logic [127:0] mem_result
);
    logic [127:0] acc_in, mul_result;
    logic [127:0] rd_line, store_line;
    logic wr_en;
    logic [DADDR_W-1:0] wr_addr;
    logic [127:0] wr_line;

    //the multiply or load right ahead made these, it is in WB by now
    assign acc_in = mem_fwd_acc ? wb_result : mem_acc;
    assign store_line = mem_fwd_store ? wb_result : mem_store_line;

    //the dot products are the only multiplies with opcode bit 28 on
    acc_unit u_acc (
        .instruction(mem_instr[24:0]), .is_dot(mem_instr[28]),
        .acc(acc_in),
        .prod_int(mem_prod_int), .prod_outer(mem_prod_outer), .prod_mid(mem_prod_mid),
        .prod_dot(mem_prod_dot),
        .rd(mul_result)
    );

    assign wr_en = data_load_en || mem_is_store;
    assign wr_addr = host_on ? data_load_addr : mem_addr;
    assign wr_line = host_on ? data_load_line : store_line;

    dmem u_dmem (
        .clk(clk),
        .rd_addr(ex_addr), .rd_line(rd_line),
        .wr_en(wr_en), .wr_addr(wr_addr), .wr_line(wr_line),
        .host_line(data_read_line)
    );

    //a store has no result, its line goes on to WB in case the next instruction loads it
    always_comb begin
        if (mem_is_mul) begin
            mem_result = mul_result;
        end else if (mem_is_load) begin
            mem_result = mem_fwd_line ? wb_result : rd_line;
        end else if (mem_is_store) begin
            mem_result = store_line;
        end else begin
            mem_result = mem_alu_result;
        end
    end
endmodule
