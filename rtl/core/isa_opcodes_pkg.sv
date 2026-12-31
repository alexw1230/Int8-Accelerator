`timescale 1ns / 1ps

//major opcodes, bits [31:25]
package isa_opcodes_pkg;
    localparam logic [6:0] OP_LEGACY = 7'h00; // bits [24:0] are an old 25bit instruction
    localparam logic [6:0] OP_ADDI = 7'h01;
    localparam logic [6:0] OP_LD = 7'h02;
    localparam logic [6:0] OP_ST = 7'h03;
    localparam logic [6:0] OP_BEQ = 7'h04;
    localparam logic [6:0] OP_BNE = 7'h05;
    localparam logic [6:0] OP_BLT = 7'h06;
    localparam logic [6:0] OP_BGE = 7'h07;
    localparam logic [6:0] OP_DP4S = 7'h08;
    localparam logic [6:0] OP_DP4SB = 7'h09;
    localparam logic [6:0] OP_RDCNT = 7'h0A;
    localparam logic [6:0] OP_HALT = 7'h7F;

    //the whole HALT instruction, also fills unused instruction memory
    localparam logic [31:0] HALT_INSTR = {OP_HALT, 25'd0};
endpackage
