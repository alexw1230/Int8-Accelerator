`timescale 1ns / 1ps

//instruction memory, written so Vivado makes it a block RAM
//the read is clocked, so the instruction shows up one edge after its address
//rd_en 0 holds the last instruction, which is how fetch stalls
module imem import core_params_pkg::*;(
    input logic clk,
    //port A, fetch
    input logic rd_en,
    input logic [PC_W-1:0] rd_addr,
    output logic [31:0] rd_instr,
    //port B, loads the program while the core is not running
    input logic wr_en,
    input logic [PC_W-1:0] wr_addr,
    input logic [31:0] wr_instr
);
    (* ram_style = "block" *) logic [31:0] mem [0:IMEM_DEPTH-1];

    always_ff @(posedge clk) begin
        if (rd_en) begin
            rd_instr <= mem[rd_addr];
        end
    end

    always_ff @(posedge clk) begin
        if (wr_en) begin
            mem[wr_addr] <= wr_instr;
        end
    end
endmodule
