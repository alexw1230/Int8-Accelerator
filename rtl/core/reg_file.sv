`timescale 1ns / 1ps

//32 x 128 register file, 3 reads, 1 write on the rising edge of clk
//small LUT memories instead of flip flops, so reset clears one register per edge
//hold rst for at least 32 edges to clear all of them
module reg_file(
    input logic clk, rst,
    input logic [4:0] rs1_addr, rs2_addr, rs3_addr,
    input logic wr_en,
    input logic [4:0] wr_addr,
    input logic [127:0] wr_data,
    output logic [127:0] rs1_data, rs2_data, rs3_data,
    output logic rs1_byp, rs2_byp, rs3_byp
);
    (* ram_style = "distributed" *) logic [127:0] regs [0:31];
    logic [4:0] clr_addr = 5'd0;
    logic mem_en;
    logic [4:0] mem_addr;
    logic [127:0] mem_data;

    //in reset the write port goes through every register and writes 0
    always_ff @(posedge clk) begin
        if (rst) begin
            clr_addr <= clr_addr + 5'd1;
        end
    end

    assign mem_en = rst || wr_en;
    assign mem_addr = rst ? clr_addr : wr_addr;
    assign mem_data = rst ? 128'd0 : wr_data;

    always_ff @(posedge clk) begin
        if (mem_en) begin
            regs[mem_addr] <= mem_data;
        end
    end

    assign rs1_byp = wr_en && (wr_addr == rs1_addr);
    assign rs2_byp = wr_en && (wr_addr == rs2_addr);
    assign rs3_byp = wr_en && (wr_addr == rs3_addr);
    assign rs1_data = rs1_byp ? wr_data : regs[rs1_addr];
    assign rs2_data = rs2_byp ? wr_data : regs[rs2_addr];
    assign rs3_data = rs3_byp ? wr_data : regs[rs3_addr];
endmodule
