`timescale 1ns / 1ps

//data memory, written so Vivado makes it out of block RAM
//one address is one 128bit line, a load reads in EX and gets the line in MEM, a store writes in MEM
//reading the line that is being written on the same edge gives the old one
//that is a load right behind a store, mem_stage forwards the new value for it
//the PC reads through the write port while the core is stopped, so loads never have to share theirs
module dmem import core_params_pkg::*;(
    input logic clk,
    input logic [DADDR_W-1:0] rd_addr,
    output logic [127:0] rd_line,
    input logic wr_en,
    input logic [DADDR_W-1:0] wr_addr,
    input logic [127:0] wr_line,
    output logic [127:0] host_line // what is at wr_addr
);
    (* ram_style = "block" *) logic [127:0] mem [0:DMEM_DEPTH-1];

    always_ff @(posedge clk) begin
        rd_line <= mem[rd_addr];
    end

    always_ff @(posedge clk) begin
        if (wr_en) begin
            mem[wr_addr] <= wr_line;
        end
        host_line <= mem[wr_addr];
    end
endmodule
