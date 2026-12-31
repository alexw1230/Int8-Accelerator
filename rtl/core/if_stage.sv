`timescale 1ns / 1ps

//fetch, the pc goes to imem and the instruction comes out one edge later, in ID
//a branch that was taken before is predicted, the pc goes to its target next and nothing is lost
//if EX finds out that was wrong it sends the right pc to imem in the same cycle, so only the instruction in ID is lost
//a stall and a redirect never come together, a load or multiply would have to share EX with the branch
module if_stage import core_params_pkg::*;(
    input logic clk, rst,
    input logic stall,
    input logic redirect, // wrong prediction in EX
    input logic [PC_W-1:0] redirect_pc,
    input logic ex_is_branch, ex_taken, // what the branch in EX really does, for the predictor
    input logic [PC_W-1:0] ex_pc, ex_target,
    input logic id_halt, // real HALT in ID
    input logic load_en,
    input logic [PC_W-1:0] load_addr,
    input logic [31:0] load_instr,
    output logic [PC_W-1:0] if_pc, // what is being fetched
    output logic if_valid,
    output logic if_pred, // predicted taken
    output logic halting,
    output logic [31:0] id_instr
);
    logic [PC_W-1:0] pc, pred_target;
    logic pred_taken;

    //nothing after a HALT is fetched, unless a wrong prediction ahead of it goes somewhere else
    assign if_pc = redirect ? redirect_pc : pc;
    assign if_valid = redirect || ~(halting || id_halt);

    //the lookup uses pc and not if_pc, redirect_pc comes too late in the cycle for that
    //so whatever is fetched right after a wrong prediction is not predicted itself
    branch_predictor u_pred (
        .clk(clk), .rst(rst),
        .pc(pc), .pred_taken(pred_taken), .pred_target(pred_target),
        .ex_is_branch(ex_is_branch), .ex_taken(ex_taken), .ex_pc(ex_pc), .ex_target(ex_target)
    );
    assign if_pred = pred_taken && ~redirect;

    always_ff @(posedge clk) begin
        if (rst) begin
            pc <= '0;
        end else if (redirect) begin
            pc <= redirect_pc + 1'b1;
        end else if (if_valid && ~stall) begin
            pc <= pred_taken ? pred_target : pc + 1'b1;
        end
    end

    //remembers the HALT once it leaves ID, a wrong prediction ahead of it cancels it
    always_ff @(posedge clk) begin
        if (rst) begin
            halting <= 1'b0;
        end else if (id_halt && ~redirect) begin
            halting <= 1'b1;
        end
    end

    //the imem output register is the instruction half of IF/ID
    imem u_imem (
        .clk(clk),
        .rd_en(~stall), .rd_addr(if_pc), .rd_instr(id_instr),
        .wr_en(load_en), .wr_addr(load_addr), .wr_instr(load_instr)
    );
endmodule
