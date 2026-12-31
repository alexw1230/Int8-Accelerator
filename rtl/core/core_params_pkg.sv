`timescale 1ns / 1ps

//memory and table sizes, keep them powers of 2
package core_params_pkg;
    localparam int IMEM_DEPTH = 1024; // instructions
    localparam int DMEM_DEPTH = 1024; // 128bit lines

    //address widths
    localparam int PC_W = $clog2(IMEM_DEPTH);
    localparam int DADDR_W = $clog2(DMEM_DEPTH);

    //branch predictor, the memories in the FPGA are 32 deep so fewer branches would not save much
    localparam int PRED_DEPTH = 32; // branches
    localparam int PRED_W = $clog2(PRED_DEPTH); // low bits of the pc pick the entry
    localparam int TAG_W = PC_W - PRED_W; // the rest tell branches with the same low bits apart
endpackage
