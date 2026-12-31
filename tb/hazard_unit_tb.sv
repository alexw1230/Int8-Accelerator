`timescale 1ns / 1ps

module hazard_unit_tb;

    // DUT signals
    logic [4:0] id_rs1_addr, id_rs2_addr, id_rs3_addr;
    logic id_uses_rs1, id_uses_rs2, id_uses_rs3;
    logic id_rs1_late, id_is_store;
    logic ex_write_en, ex_is_mul, ex_is_load;
    logic [4:0] ex_dest_reg;
    logic mem_write_en;
    logic [4:0] mem_dest_reg;
    logic id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem;
    logic id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb;
    logic id_fwd_acc, id_fwd_store;
    logic stall;

    hazard_unit dut (
        .id_rs1_addr(id_rs1_addr),
        .id_rs2_addr(id_rs2_addr),
        .id_rs3_addr(id_rs3_addr),
        .id_uses_rs1(id_uses_rs1),
        .id_uses_rs2(id_uses_rs2),
        .id_uses_rs3(id_uses_rs3),
        .id_rs1_late(id_rs1_late),
        .id_is_store(id_is_store),
        .ex_write_en(ex_write_en),
        .ex_is_mul(ex_is_mul),
        .ex_is_load(ex_is_load),
        .ex_dest_reg(ex_dest_reg),
        .mem_write_en(mem_write_en),
        .mem_dest_reg(mem_dest_reg),
        .id_fwd_rs1_mem(id_fwd_rs1_mem),
        .id_fwd_rs2_mem(id_fwd_rs2_mem),
        .id_fwd_rs3_mem(id_fwd_rs3_mem),
        .id_fwd_rs1_wb(id_fwd_rs1_wb),
        .id_fwd_rs2_wb(id_fwd_rs2_wb),
        .id_fwd_rs3_wb(id_fwd_rs3_wb),
        .id_fwd_acc(id_fwd_acc),
        .id_fwd_store(id_fwd_store),
        .stall(stall)
    );

    //counters
    int num_tests = 0;
    int num_errors = 0;

    //apply inputs and check outputs against known
    task automatic check(
        input string name,
        input logic ex_we, // ex_write_en
        input logic [1:0] ex_kind, // {ex_is_mul, ex_is_load}
        input logic [4:0] ex_dest,
        input logic mem_we, // mem_write_en
        input logic [4:0] mem_dest,
        input logic [4:0] a1, // id_rs1_addr
        input logic [4:0] a2, // id_rs2_addr
        input logic [4:0] a3, // id_rs3_addr
        input logic [2:0] uses, // {rs1, rs2, rs3}
        input logic [1:0] late, // {id_rs1_late, id_is_store}
        input logic [2:0] exp_mem, // {rs1, rs2, rs3}
        input logic [2:0] exp_wb, // {rs1, rs2, rs3}
        input logic [1:0] exp_late, // {fwd_acc, fwd_store}
        input logic exp_stall // the forwards are ignored on a stall, EX gets a bubble
    );
        logic [2:0] got_mem, got_wb;
        logic [1:0] got_late;
        logic ok;

        ex_write_en = ex_we;
        {ex_is_mul, ex_is_load} = ex_kind;
        ex_dest_reg = ex_dest;
        mem_write_en = mem_we;
        mem_dest_reg = mem_dest;
        id_rs1_addr = a1;
        id_rs2_addr = a2;
        id_rs3_addr = a3;
        {id_uses_rs1, id_uses_rs2, id_uses_rs3} = uses;
        {id_rs1_late, id_is_store} = late;
        #10;//wait 10 between cases

        num_tests++;

        got_mem = {id_fwd_rs1_mem, id_fwd_rs2_mem, id_fwd_rs3_mem};
        got_wb = {id_fwd_rs1_wb, id_fwd_rs2_wb, id_fwd_rs3_wb};
        got_late = {id_fwd_acc, id_fwd_store};

        //check if res is correct
        ok = (stall === exp_stall) &&
             (exp_stall || (got_mem === exp_mem && got_wb === exp_wb && got_late === exp_late));

        if (ok) begin
            $display("PASS %-8s mem=%b wb=%b late=%b stall=%b", name, got_mem, got_wb, got_late, stall);
        end else begin
            num_errors++;
            $display("FAIL %-8s src=$%0d $%0d $%0d uses=%b late=%b", name, a1, a2, a3, uses, late);
            $display("    EX we=%b kind=%b dest=$%0d  MEM we=%b dest=$%0d", ex_we, ex_kind, ex_dest, mem_we, mem_dest);
            $display("    got mem=%b wb=%b late=%b stall=%b", got_mem, got_wb, got_late, stall);
            $display("    exp mem=%b wb=%b late=%b stall=%b", exp_mem, exp_wb, exp_late, exp_stall);
        end
    endtask

    // Test cases
    initial begin
        //WRITER IN EX, forward from MEM next cycle

        // a) normal: SIMALS $4, $9, $14, $27 in ID, an AU to $14 in EX -> rs2
        check("MEM 1", 1'b1, 2'b00, 5'd14, 1'b0, 5'd0,
            5'd9, 5'd14, 5'd27, 3'b111, 2'b10, 3'b010, 3'b000, 2'b00, 1'b0);

        // b) edge: only rs1 matches, rs2 $24 and rs3 $27 are each one bit away from $25
        check("MEM 2", 1'b1, 2'b00, 5'd25, 1'b0, 5'd0,
            5'd25, 5'd24, 5'd27, 3'b111, 2'b10, 3'b100, 3'b000, 2'b00, 1'b0);

        // c) edge: all three srcs match at once
        check("MEM 3", 1'b1, 2'b00, 5'd31, 1'b0, 5'd0,
            5'd31, 5'd31, 5'd31, 3'b111, 2'b10, 3'b111, 3'b000, 2'b00, 1'b0);

        //WRITER IN MEM, forward from WB next cycle

        // a) normal: same SIMALS, the AU to $14 is one further ahead
        check("WB 1", 1'b0, 2'b00, 5'd0, 1'b1, 5'd14,
            5'd9, 5'd14, 5'd27, 3'b111, 2'b10, 3'b000, 3'b010, 2'b00, 1'b0);

        // b) edge: only rs3 matches, rs1 $3 and rs2 $5 share bits with $7
        check("WB 2", 1'b0, 2'b00, 5'd0, 1'b1, 5'd7,
            5'd3, 5'd5, 5'd7, 3'b111, 2'b10, 3'b000, 3'b001, 2'b00, 1'b0);

        // c) edge: all three srcs match at once
        check("WB 3", 1'b0, 2'b00, 5'd0, 1'b1, 5'd31,
            5'd31, 5'd31, 5'd31, 3'b111, 2'b10, 3'b000, 3'b111, 2'b00, 1'b0);

        //BOTH

        // a) edge: both write $28, the one in EX is newer so only that one is used
        check("BOTH 1", 1'b1, 2'b00, 5'd28, 1'b1, 5'd28,
            5'd28, 5'd28, 5'd0, 3'b110, 2'b00, 3'b110, 3'b000, 2'b00, 1'b0);

        // b) edge: different srcs from different places in the same cycle
        check("BOTH 2", 1'b1, 2'b00, 5'd10, 1'b1, 5'd12,
            5'd10, 5'd11, 5'd12, 3'b111, 2'b10, 3'b100, 3'b001, 2'b00, 1'b0);

        //NOT A REAL WRITE OR NOT A REAL SRC

        // a) edge: write_en 0 in both with every address matching
        check("NONE 1", 1'b0, 2'b00, 5'd9, 1'b0, 5'd9,
            5'd9, 5'd9, 5'd9, 3'b111, 2'b00, 3'b000, 3'b000, 2'b00, 1'b0);

        // b) edge: MLHCU $6, $8, 5 in ID, the constant 5 is in the rs2 field and equals both dests
        check("NONE 2", 1'b1, 2'b00, 5'd5, 1'b1, 5'd5,
            5'd8, 5'd5, 5'd20, 3'b100, 2'b00, 3'b000, 3'b000, 2'b00, 1'b0);

        // c) edge: a bubble in ID uses nothing, so a multiply ahead of it does not stall
        check("NONE 3", 1'b1, 2'b10, 5'd9, 1'b1, 5'd9,
            5'd9, 5'd9, 5'd9, 3'b000, 2'b00, 3'b000, 3'b000, 2'b00, 1'b0);

        //STALL

        // a) normal: MLHU to $5 in EX, AU $6, $1, $5 in ID has to wait
        check("STALL 1", 1'b1, 2'b10, 5'd5, 1'b0, 5'd0,
            5'd1, 5'd5, 5'd2, 3'b110, 2'b00, 3'b000, 3'b000, 2'b00, 1'b1);

        // b) normal: one cycle later the MLHU is in MEM, a bubble is in EX and the AU can go
        check("STALL 2", 1'b0, 2'b00, 5'd0, 1'b1, 5'd5,
            5'd1, 5'd5, 5'd2, 3'b110, 2'b00, 3'b000, 3'b010, 2'b00, 1'b0);

        // c) edge: the inst in ID does not read the multiply result, no stall
        check("STALL 3", 1'b1, 2'b10, 5'd5, 1'b0, 5'd0,
            5'd1, 5'd4, 5'd5, 3'b110, 2'b00, 3'b000, 3'b000, 2'b00, 1'b0);

        // d) edge: a multiply to $0 has write_en 0, reading $0 does not stall
        check("STALL 4", 1'b0, 2'b10, 5'd0, 1'b0, 5'd0,
            5'd0, 5'd0, 5'd0, 3'b111, 2'b00, 3'b000, 3'b000, 2'b00, 1'b0);

        // e) edge: SIMALS $8, $1, $2, $5 needs $5 to multiply, so rs3 stalls
        check("STALL 5", 1'b1, 2'b10, 5'd5, 1'b0, 5'd0,
            5'd1, 5'd2, 5'd5, 3'b111, 2'b10, 3'b000, 3'b000, 2'b00, 1'b1);

        // f) edge: MLHU $6, $5, $1 multiplies its rs1, so that is not an accumulator and it stalls
        check("STALL 6", 1'b1, 2'b10, 5'd5, 1'b0, 5'd0,
            5'd5, 5'd1, 5'd9, 3'b110, 2'b00, 3'b000, 3'b000, 2'b00, 1'b1);

        //ACCUMULATOR

        // a) normal: two SIMALS in a row into $4, no stall and nothing forwarded in EX
        check("ACC 1", 1'b1, 2'b10, 5'd4, 1'b0, 5'd0,
            5'd4, 5'd2, 5'd3, 3'b111, 2'b10, 3'b000, 3'b000, 2'b10, 1'b0);

        // b) edge: three in a row, $4 is written in EX and in MEM and only the newest counts
        check("ACC 2", 1'b1, 2'b10, 5'd4, 1'b1, 5'd4,
            5'd4, 5'd2, 5'd3, 3'b111, 2'b10, 3'b000, 3'b000, 2'b10, 1'b0);

        // c) edge: SIMALS $4, $4, $4, $3 also multiplies $4, so it still has to stall
        check("ACC 3", 1'b1, 2'b10, 5'd4, 1'b0, 5'd0,
            5'd4, 5'd4, 5'd3, 3'b111, 2'b10, 3'b000, 3'b000, 2'b00, 1'b1);

        // d) edge: the accumulator comes from an AU, that is a normal forward from MEM
        check("ACC 4", 1'b1, 2'b00, 5'd4, 1'b0, 5'd0,
            5'd4, 5'd2, 5'd3, 3'b111, 2'b10, 3'b100, 3'b000, 2'b00, 1'b0);

        // e) edge: the multiply is one further ahead, that is a normal forward from WB
        check("ACC 5", 1'b0, 2'b00, 5'd0, 1'b1, 5'd4,
            5'd4, 5'd2, 5'd3, 3'b111, 2'b10, 3'b000, 3'b100, 2'b00, 1'b0);

        //LOAD IN EX

        // a) normal: LD to $5 in EX, AU $6, $1, $5 in ID has to wait
        check("LD 1", 1'b1, 2'b01, 5'd5, 1'b0, 5'd0,
            5'd1, 5'd5, 5'd2, 3'b110, 2'b00, 3'b000, 3'b000, 2'b00, 1'b1);

        // b) normal: one cycle later the load is in MEM, normal forward from WB
        check("LD 2", 1'b0, 2'b00, 5'd0, 1'b1, 5'd5,
            5'd1, 5'd5, 5'd2, 3'b110, 2'b00, 3'b000, 3'b010, 2'b00, 1'b0);

        // c) edge: loading an accumulator, SIMALS $5, $5, $2, $3 does not wait
        check("LD 3", 1'b1, 2'b01, 5'd5, 1'b0, 5'd0,
            5'd5, 5'd2, 5'd3, 3'b111, 2'b10, 3'b000, 3'b000, 2'b10, 1'b0);

        // d) edge: LD $6, 0($5) needs the loaded address in EX, so it waits
        check("LD 4", 1'b1, 2'b01, 5'd5, 1'b0, 5'd0,
            5'd5, 5'd0, 5'd0, 3'b100, 2'b00, 3'b000, 3'b000, 2'b00, 1'b1);

        //STORE IN ID

        // a) normal: ST $4, 0($2) right behind the multiply that makes $4, no stall
        check("ST 1", 1'b1, 2'b10, 5'd4, 1'b0, 5'd0,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b000, 2'b01, 1'b0);

        // b) normal: right behind the load of $4, this is how memory gets copied
        check("ST 2", 1'b1, 2'b01, 5'd4, 1'b0, 5'd0,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b000, 2'b01, 1'b0);

        // c) normal: $4 comes from an AU, that is a normal forward from MEM
        check("ST 3", 1'b1, 2'b00, 5'd4, 1'b0, 5'd0,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b010, 3'b000, 2'b00, 1'b0);

        // d) normal: the multiply is one further ahead, normal forward from WB
        check("ST 4", 1'b0, 2'b00, 5'd0, 1'b1, 5'd4,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b010, 2'b00, 1'b0);

        // e) edge: the base address comes from the load, that is needed in EX so it waits
        check("ST 5", 1'b1, 2'b01, 5'd2, 1'b0, 5'd0,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b000, 2'b00, 1'b1);

        // f) edge: ST $4, 0($4) uses it as both, so it still waits
        check("ST 6", 1'b1, 2'b10, 5'd4, 1'b0, 5'd0,
            5'd4, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b000, 2'b00, 1'b1);

        // g) edge: $4 is written in EX and in MEM, only the newest counts
        check("ST 7", 1'b1, 2'b10, 5'd4, 1'b1, 5'd4,
            5'd2, 5'd4, 5'd0, 3'b110, 2'b01, 3'b000, 3'b000, 2'b01, 1'b0);

        // Summary
        $display("------------------------------------------------");
        $display("%0d tests, %0d errors -> %s", num_tests, num_errors,
                 (num_errors == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule
