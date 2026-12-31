`timescale 1ns / 1ps

//multiply half of DP4S and DP4SB, in EX, 16 products of two signed bytes
//4 products for each word of the result, acc_unit adds them up in MEM
//DP4S multiplies word by word, DP4SB uses one word of rs3 for all of them
(* use_dsp = "yes" *) // 0.5 ns faster than building them from LUTs
module dot_unit import alu_pkg::*;(
    input logic broadcast, // DP4SB
    input logic [1:0] idx, // which word of rs3 for DP4SB
    input logic [127:0] rs2, rs3,
    output logic [255:0] prod_dot // 16 x 16bit
);
    logic [1:0] sel0, sel1, sel2, sel3;
    logic [31:0] word0, word1, word2, word3;

    //the selects come from the instruction alone, so rs3 only goes through one mux for both
    assign sel0 = broadcast ? idx : 2'd0;
    assign sel1 = broadcast ? idx : 2'd1;
    assign sel2 = broadcast ? idx : 2'd2;
    assign sel3 = broadcast ? idx : 2'd3;
    assign word0 = pick_word(rs3, sel0);
    assign word1 = pick_word(rs3, sel1);
    assign word2 = pick_word(rs3, sel2);
    assign word3 = pick_word(rs3, sel3);

    assign prod_dot[15:0] = $signed(rs2[7:0]) * $signed(word0[7:0]);
    assign prod_dot[31:16] = $signed(rs2[15:8]) * $signed(word0[15:8]);
    assign prod_dot[47:32] = $signed(rs2[23:16]) * $signed(word0[23:16]);
    assign prod_dot[63:48] = $signed(rs2[31:24]) * $signed(word0[31:24]);

    assign prod_dot[79:64] = $signed(rs2[39:32]) * $signed(word1[7:0]);
    assign prod_dot[95:80] = $signed(rs2[47:40]) * $signed(word1[15:8]);
    assign prod_dot[111:96] = $signed(rs2[55:48]) * $signed(word1[23:16]);
    assign prod_dot[127:112] = $signed(rs2[63:56]) * $signed(word1[31:24]);

    assign prod_dot[143:128] = $signed(rs2[71:64]) * $signed(word2[7:0]);
    assign prod_dot[159:144] = $signed(rs2[79:72]) * $signed(word2[15:8]);
    assign prod_dot[175:160] = $signed(rs2[87:80]) * $signed(word2[23:16]);
    assign prod_dot[191:176] = $signed(rs2[95:88]) * $signed(word2[31:24]);

    assign prod_dot[207:192] = $signed(rs2[103:96]) * $signed(word3[7:0]);
    assign prod_dot[223:208] = $signed(rs2[111:104]) * $signed(word3[15:8]);
    assign prod_dot[239:224] = $signed(rs2[119:112]) * $signed(word3[23:16]);
    assign prod_dot[255:240] = $signed(rs2[127:120]) * $signed(word3[31:24]);
endmodule
