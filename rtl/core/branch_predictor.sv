`timescale 1ns / 1ps

//remembers the last branches that were taken: where they went and a 2 bit counter
//fetch looks up its pc here, and goes to the target if the counter says 2 or 3
//the pc itself says if it is the right branch, so anything that is found really is a branch
//small LUT memory like the reg file, so hold rst for at least PRED_DEPTH edges to clear it
module branch_predictor import core_params_pkg::*;(
    input logic clk, rst,
    //lookup
    input logic [PC_W-1:0] pc,
    output logic pred_taken,
    output logic [PC_W-1:0] pred_target,
    //what the branch in EX really did
    input logic ex_is_branch, ex_taken,
    input logic [PC_W-1:0] ex_pc, ex_target
);
    //one entry is {valid, tag, count, target}
    localparam int ENTRY_W = 1 + TAG_W + 2 + PC_W;
    (* ram_style = "distributed" *) logic [ENTRY_W-1:0] entries [0:PRED_DEPTH-1];

    logic valid, old_valid;
    logic [TAG_W-1:0] tag, old_tag;
    logic [1:0] count, old_count, new_count;
    logic [PC_W-1:0] old_target;

    logic up_en, up_taken, old_hit;
    logic [PC_W-1:0] up_pc, up_target;

    logic [PRED_W-1:0] clr_addr = '0;
    logic mem_en;
    logic [PRED_W-1:0] mem_addr;
    logic [ENTRY_W-1:0] mem_data;

    //LOOKUP
    assign {valid, tag, count, pred_target} = entries[pc[PRED_W-1:0]];
    assign pred_taken = valid && (tag == pc[PC_W-1:PRED_W]) && count[1];

    //UPDATE
    //one cycle after EX, the compare in EX is late so the table does not wait for it
    always_ff @(posedge clk) begin
        up_en <= ex_is_branch && ~rst;
        up_taken <= ex_taken;
        up_pc <= ex_pc;
        up_target <= ex_target;
    end

    assign {old_valid, old_tag, old_count, old_target} = entries[up_pc[PRED_W-1:0]];
    assign old_hit = old_valid && (old_tag == up_pc[PC_W-1:PRED_W]);

    //0 and 1 are not taken, 2 and 3 are taken, a new branch starts at 2
    always_comb begin
        if (~old_hit) begin
            new_count = 2'd2;
        end else if (up_taken) begin
            new_count = (old_count == 2'd3) ? 2'd3 : old_count + 2'd1;
        end else begin
            new_count = (old_count == 2'd0) ? 2'd0 : old_count - 2'd1;
        end
    end

    //a branch that was never taken does not need an entry
    assign mem_en = rst || (up_en && (up_taken || old_hit));
    assign mem_addr = rst ? clr_addr : up_pc[PRED_W-1:0];
    assign mem_data = rst ? '0 : {1'b1, up_pc[PC_W-1:PRED_W], new_count, up_target};

    always_ff @(posedge clk) begin
        if (rst) begin
            clr_addr <= clr_addr + 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (mem_en) begin
            entries[mem_addr] <= mem_data;
        end
    end
endmodule
