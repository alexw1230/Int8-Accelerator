`timescale 1ns / 1ps

//forwarding and stalls, decided in ID and saved in ID/EX so EX starts with the answer
//EX and MEM never stall, so the inst in EX now is in MEM next cycle and the one in MEM is in WB
module hazard_unit(
    input logic [4:0] id_rs1_addr, id_rs2_addr, id_rs3_addr,
    input logic id_uses_rs1, id_uses_rs2, id_uses_rs3,
    input logic id_rs1_late,
    input logic id_is_store,
    input logic ex_write_en, ex_is_mul, ex_is_load,
    input logic [4:0] ex_dest_reg,
    input logic mem_write_en,
    input logic [4:0] mem_dest_reg,
    output logic id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem, // take the MEM value in EX
    output logic id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb, // take the WB value in EX
    output logic id_fwd_acc, // take the WB value for the accumulator in MEM
    output logic id_fwd_store, // take the WB value for the line to store in MEM
    output logic stall
);
    logic ex_hit_rs1, ex_hit_rs2, ex_hit_rs3;
    logic mem_hit_rs1, mem_hit_rs2, mem_hit_rs3;
    logic ex_late;

    //is a src of the inst in ID being written by the one in EX or in MEM
    assign ex_hit_rs1 = ex_write_en && id_uses_rs1 && (ex_dest_reg == id_rs1_addr);
    assign ex_hit_rs2 = ex_write_en && id_uses_rs2 && (ex_dest_reg == id_rs2_addr);
    assign ex_hit_rs3 = ex_write_en && id_uses_rs3 && (ex_dest_reg == id_rs3_addr);
    assign mem_hit_rs1 = mem_write_en && id_uses_rs1 && (mem_dest_reg == id_rs1_addr);
    assign mem_hit_rs2 = mem_write_en && id_uses_rs2 && (mem_dest_reg == id_rs2_addr);
    assign mem_hit_rs3 = mem_write_en && id_uses_rs3 && (mem_dest_reg == id_rs3_addr);

    //a multiply or a load in EX has nothing to forward next cycle, its result comes at the end of MEM
    assign ex_late = ex_is_mul || ex_is_load;
    assign id_fwd_rs1_mem = ex_hit_rs1 && ~ex_late;
    assign id_fwd_rs2_mem = ex_hit_rs2 && ~ex_late;
    assign id_fwd_rs3_mem = ex_hit_rs3 && ~ex_late;

    //the one in EX is newer so it wins if both write the reg
    assign id_fwd_rs1_wb = mem_hit_rs1 && ~ex_hit_rs1;
    assign id_fwd_rs2_wb = mem_hit_rs2 && ~ex_hit_rs2;
    assign id_fwd_rs3_wb = mem_hit_rs3 && ~ex_hit_rs3;

    //so whoever needs that result in EX waits a cycle
    //an accumulator and a line to store are not needed until MEM, by then the result is in WB
    assign id_fwd_acc = ex_hit_rs1 && ex_late && id_rs1_late;
    assign id_fwd_store = ex_hit_rs2 && ex_late && id_is_store;
    assign stall = ex_late && ((ex_hit_rs1 && ~id_rs1_late) || (ex_hit_rs2 && ~id_is_store) || ex_hit_rs3);
endmodule
