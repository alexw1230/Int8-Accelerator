`timescale 1ns / 1ps

//add and saturate half of R4 and the dot products, in MEM, MLHU and MLHCU just pass through
module acc_unit import alu_pkg::*;(
    input logic [24:0] instruction,
    input logic is_dot, // DP4S or DP4SB
    input logic [127:0] acc, // rs1
    input logic [127:0] prod_int, prod_outer,
    input logic [135:0] prod_mid,
    input logic [255:0] prod_dot,
    output logic [127:0] rd
);
    logic sub;
    logic [127:0] sum_int, sum_long, sum_dot;

    assign sub = instruction[21];

    assign sum_int[31:0] = acc_sat32(acc[31:0], prod_int[31:0], sub);
    assign sum_int[63:32] = acc_sat32(acc[63:32], prod_int[63:32], sub);
    assign sum_int[95:64] = acc_sat32(acc[95:64], prod_int[95:64], sub);
    assign sum_int[127:96] = acc_sat32(acc[127:96], prod_int[127:96], sub);
    assign sum_long[63:0] = acc_sat64(acc[63:0], prod_outer[63:0], prod_mid[33:0], prod_mid[67:34], sub);
    assign sum_long[127:64] = acc_sat64(acc[127:64], prod_outer[127:64], prod_mid[101:68], prod_mid[135:102], sub);

    assign sum_dot[31:0] = acc_dot32(acc[31:0], prod_dot[63:0]);
    assign sum_dot[63:32] = acc_dot32(acc[63:32], prod_dot[127:64]);
    assign sum_dot[95:64] = acc_dot32(acc[95:64], prod_dot[191:128]);
    assign sum_dot[127:96] = acc_dot32(acc[127:96], prod_dot[255:192]);

    always_comb begin
        if (is_dot) begin
            rd = sum_dot;
        end else if (instruction[23]) begin
            rd = prod_int; // MLHU, MLHCU have nothing to add
        end else begin
            rd = instruction[22] ? sum_long : sum_int;
        end
    end
endmodule
