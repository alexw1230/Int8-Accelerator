`timescale 1ns / 1ps

//multiply half of R4, MLHU and MLHCU, in EX
//every op shares 4 small and 2 big multipliers, so pick the operands first
//the big products are left in three pieces, acc_unit adds them up in MEM
module mul_unit(
    input logic [24:0] instruction,
    input logic [127:0] rs1, rs2, rs3,
    output logic [127:0] prod_int, // 4 x 32bit
    output logic [127:0] prod_outer, // 2 x 64bit
    output logic [135:0] prod_mid // 2 x 2 x 34bit
);
    logic is_r4, high, use_const;
    logic signed [16:0] a0, a1, a2, a3, b0, b1, b2, b3;
    logic [31:0] la0, la1, lb0, lb1;
    logic signed [17:0] al0, al1, bl0, bl1;
    logic signed [14:0] ah0, ah1, bh0, bh1;

    assign is_r4 = ~instruction[23];
    assign high = instruction[20];
    assign use_const = instruction[16]; // MLHCU, ignored for R4

    //17 bits so the same multiplier does signed (R4) and unsigned (MLHU, MLHCU)
    assign a0 = is_r4 ? (high ? {rs3[31], rs3[31:16]} : {rs3[15], rs3[15:0]}) : {1'b0, rs1[15:0]};
    assign a1 = is_r4 ? (high ? {rs3[63], rs3[63:48]} : {rs3[47], rs3[47:32]}) : {1'b0, rs1[47:32]};
    assign a2 = is_r4 ? (high ? {rs3[95], rs3[95:80]} : {rs3[79], rs3[79:64]}) : {1'b0, rs1[79:64]};
    assign a3 = is_r4 ? (high ? {rs3[127], rs3[127:112]} : {rs3[111], rs3[111:96]}) : {1'b0, rs1[111:96]};
    assign b0 = is_r4 ? (high ? {rs2[31], rs2[31:16]} : {rs2[15], rs2[15:0]}) : (use_const ? {12'd0, instruction[14:10]} : {1'b0, rs2[15:0]});
    assign b1 = is_r4 ? (high ? {rs2[63], rs2[63:48]} : {rs2[47], rs2[47:32]}) : (use_const ? {12'd0, instruction[14:10]} : {1'b0, rs2[47:32]});
    assign b2 = is_r4 ? (high ? {rs2[95], rs2[95:80]} : {rs2[79], rs2[79:64]}) : (use_const ? {12'd0, instruction[14:10]} : {1'b0, rs2[79:64]});
    assign b3 = is_r4 ? (high ? {rs2[127], rs2[127:112]} : {rs2[111], rs2[111:96]}) : (use_const ? {12'd0, instruction[14:10]} : {1'b0, rs2[111:96]});
    assign la0 = high ? rs3[63:32] : rs3[31:0];
    assign la1 = high ? rs3[127:96] : rs3[95:64];
    assign lb0 = high ? rs2[63:32] : rs2[31:0];
    assign lb1 = high ? rs2[127:96] : rs2[95:64];

    assign prod_int[31:0] = a0 * b0;
    assign prod_int[63:32] = a1 * b1;
    assign prod_int[95:64] = a2 * b2;
    assign prod_int[127:96] = a3 * b3;

    //32 x 32 does not fit in one DSP, so split each side into high 15 signed and low 17 unsigned
    //product = high*high * 2^34 + high*low * 2^17 + low*high * 2^17 + low*low
    //outer has the first and last side by side, mid has the two in the middle
    assign al0 = {1'b0, la0[16:0]};
    assign al1 = {1'b0, la1[16:0]};
    assign bl0 = {1'b0, lb0[16:0]};
    assign bl1 = {1'b0, lb1[16:0]};
    assign ah0 = la0[31:17];
    assign ah1 = la1[31:17];
    assign bh0 = lb0[31:17];
    assign bh1 = lb1[31:17];
    assign prod_outer[33:0] = al0 * bl0;
    assign prod_outer[63:34] = ah0 * bh0;
    assign prod_outer[97:64] = al1 * bl1;
    assign prod_outer[127:98] = ah1 * bh1;
    assign prod_mid[33:0] = ah0 * bl0;
    assign prod_mid[67:34] = al0 * bh0;
    assign prod_mid[101:68] = ah1 * bl1;
    assign prod_mid[135:102] = al1 * bh1;
endmodule
