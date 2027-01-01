`timescale 1ns / 1ps

module mm_core_tb import core_params_pkg::*, isa_opcodes_pkg::*;;

    //programs to run, one after another, take names out to run fewer
    //each one needs NAME.mem and NAME_exp.mem and writes NAME_results.txt
    localparam int NUM_PROGS = 20;
    string PROGS [0:NUM_PROGS-1] = '{"main", "bringup", "allinstr", "endbuf", "fwd", "nofwd", "hazards",
        "memory", "random", "loops", "random_br",
        "mm_simple_16x16x16", "mm_tuned_16x16x16", "mm_simple_32x32x32", "mm_tuned_32x32x32",
        "dots", "random_dot", "mm_int8_16x16x16", "mm_int8_32x32x32", "mlp_16"};
    //from the reference model, an extra stall or a wrong prediction still gives the right registers
    int EXP_CYCLES [0:NUM_PROGS-1] = '{69, 69, 69, 69, 70, 69, 74, 59, 1082, 311, 773,
        4716, 1536, 35020, 12241, 52, 1121, 423, 3440, 20866};
    int EXP_STALLS [0:NUM_PROGS-1] = '{0, 0, 0, 0, 1, 0, 5, 5, 77, 16, 7,
        0, 1, 0, 2, 5, 116, 0, 0, 0};
    int EXP_BRANCHES [0:NUM_PROGS-1] = '{0, 0, 0, 0, 0, 0, 0, 0, 0, 89, 266,
        592, 35, 4384, 266, 1, 0, 18, 134, 771};
    int EXP_MISPREDICTS [0:NUM_PROGS-1] = '{0, 0, 0, 0, 0, 0, 0, 0, 0, 45, 68,
        84, 4, 292, 15, 1, 0, 3, 8, 57};
    //1 if it also has NAME_data.mem and NAME_data_exp.mem, otherwise the data memory has to stay all 0
    int HAS_DATA [0:NUM_PROGS-1] = '{0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1,
        1, 1, 1, 1, 1, 1, 1, 1, 1};
    //a program with more cycles than this only gets its final values in the results file, the log of a long one is huge
    localparam int LOG_CYCLES = 2000;

    logic clk;
    logic rst;
    logic load_en;
    logic [PC_W-1:0] load_addr;
    logic [31:0] load_instr;
    logic data_load_en;
    logic [DADDR_W-1:0] data_load_addr;
    logic [127:0] data_load_line, data_read_line;
    logic halted;
    logic [31:0] cycles, retired, stalls, branches, mispredicts;

    mm_core dut (
        .clk(clk), .rst(rst),
        .load_en(load_en), .load_addr(load_addr), .load_instr(load_instr),
        .data_load_en(data_load_en), .data_load_addr(data_load_addr), .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .halted(halted), .cycles(cycles), .retired(retired), .stalls(stalls),
        .branches(branches), .mispredicts(mispredicts)
    );

    //10ns clock
    initial clk = 1'b0;
    always #5 clk = ~clk;

    //program, data, expected registers and data, and the results file
    logic [31:0] prog [0:IMEM_DEPTH-1];
    logic [127:0] data [0:DMEM_DEPTH-1];
    logic [127:0] exp_regs [0:31];
    logic [127:0] exp_data [0:DMEM_DEPTH-1];
    int fd;

    //counters
    int errors;
    int bad_progs;

    string R4_NAMES [0:7] = '{"SIMALS", "SIMAHS", "SIMSLS", "SIMSHS", "SLMALS", "SLMAHS", "SLMSLS", "SLMSHS"};
    string R3_NAMES [0:15] = '{"NOP", "ABSDB", "AU", "CNT1W", "AHS", "AND", "BCW", "MAXWS", "MINWS", "MLHU", "MLHCU", "OR", "CNTLZ", "ROTW", "SFWU", "SFHS"};

    //turn an instruction back into assembly, for reporting purposes ONLY
    function automatic string disasm(input logic [31:0] i);
        logic [3:0] op;
        string name;
        op = i[18:15];
        if (i == HALT_INSTR) begin
            return "HALT";
        end
        if (i[31:25] == OP_ADDI) begin
            return $sformatf("ADDI $%0d, $%0d, %0d", i[4:0], i[9:5], $signed(i[24:10]));
        end
        if (i[31:25] == OP_LD) begin
            return $sformatf("LD $%0d, %0d($%0d)", i[4:0], $signed(i[24:10]), i[9:5]);
        end
        if (i[31:25] == OP_ST) begin
            return $sformatf("ST $%0d, %0d($%0d)", i[14:10], $signed({i[24:15], i[4:0]}), i[9:5]);
        end
        if (i[31:27] == 5'b00001) begin
            case (i[26:25])
                2'd0: name = "BEQ";
                2'd1: name = "BNE";
                2'd2: name = "BLT";
                2'd3: name = "BGE";
            endcase
            return $sformatf("%s $%0d, $%0d, %0d", name, i[9:5], i[14:10], $signed({i[24:15], i[4:0]}));
        end
        if (i[31:25] == OP_DP4S) begin
            return $sformatf("DP4S $%0d, $%0d, $%0d, $%0d", i[4:0], i[9:5], i[14:10], i[19:15]);
        end
        if (i[31:25] == OP_DP4SB) begin
            return $sformatf("DP4SB $%0d, $%0d, $%0d, $%0d, %0d", i[4:0], i[9:5], i[14:10], i[19:15], i[21:20]);
        end
        if (i[31:25] == OP_RDCNT) begin
            return $sformatf("RDCNT $%0d, %0d", i[4:0], i[12:10]);
        end
        if (i[31:25] != OP_LEGACY) begin
            return $sformatf("new opcode %02h", i[31:25]);
        end
        if (!i[24]) begin
            return $sformatf("LI $%0d, %0d, 0x%04h", i[4:0], i[23:21], i[20:5]);
        end
        if (!i[23]) begin
            return $sformatf("%s $%0d, $%0d, $%0d, $%0d", R4_NAMES[i[22:20]], i[4:0], i[9:5], i[14:10], i[19:15]);
        end
        if (op == 4'd0) begin
            return "NOP";
        end
        if (op == 4'd3 || op == 4'd6 || op == 4'd12) begin
            return $sformatf("%s $%0d, $%0d", R3_NAMES[op], i[4:0], i[9:5]);
        end
        if (op == 4'd10) begin
            return $sformatf("MLHCU $%0d, $%0d, %0d", i[4:0], i[9:5], i[14:10]);
        end
        return $sformatf("%s $%0d, $%0d, $%0d", R3_NAMES[op], i[4:0], i[9:5], i[14:10]);
    endfunction

    //128bit hex with an underscore between halfwords
    function automatic string hx(input logic [127:0] v);
        return $sformatf("%h_%h_%h_%h_%h_%h_%h_%h", v[127:112], v[111:96], v[95:80], v[79:64],
            v[63:48], v[47:32], v[31:16], v[15:0]);
    endfunction

    //what is in a stage
    task automatic stage_line(input string name, input logic valid, input logic [PC_W-1:0] pc, input logic [31:0] instr);
        if (valid) begin
            $fdisplay(fd, "%s pc=%0d  %s", name, pc, disasm(instr));
        end else begin
            $fdisplay(fd, "%s (bubble)", name);
        end
    endtask

    //source in ID, only shown when the instruction reads it
    task automatic id_line(
        input string name,
        input logic uses,
        input logic [4:0] addr,
        input logic byp,
        input logic [127:0] val
    );
        if (uses) begin
            $fdisplay(fd, "    %s=$%0d  byp=%b data=%s", name, addr, byp, hx(val));
        end
    endtask

    //source in EX, only shown when it was forwarded
    task automatic ex_line(input string name, input logic from_mem, input logic from_wb, input logic [127:0] val);
        if (from_mem || from_wb) begin
            $fdisplay(fd, "    %s from %s = %s", name, from_mem ? "MEM" : "WB ", hx(val));
        end
    endtask

    //cycle block print, sampled at the falling edge
    task automatic log_cycle();
        $fdisplay(fd, "==== Cycle %0d  stall=%b halting=%b ====", cycles + 1, dut.stall, dut.halting);
        if (dut.if_valid) begin
            $fdisplay(fd, "IF  pc=%0d", dut.if_pc);
        end else begin
            $fdisplay(fd, "IF  (stopped)");
        end
        stage_line("ID ", dut.id_valid, dut.id_pc, dut.id_instr);
        id_line("rs1", dut.id_uses_rs1, dut.id_rs1_addr, dut.id_rs1_byp, dut.id_rs1_data);
        id_line("rs2", dut.id_uses_rs2, dut.id_rs2_addr, dut.id_rs2_byp, dut.id_rs2_data);
        id_line("rs3", dut.id_uses_rs3, dut.id_rs3_addr, dut.id_rs3_byp, dut.id_rs3_data);
        stage_line("EX ", dut.ex_valid, dut.ex_pc, dut.ex_instr);
        ex_line("rs1", dut.ex_fwd_rs1_mem, dut.ex_fwd_rs1_wb, dut.u_ex.ex_rs1);
        ex_line("rs2", dut.ex_fwd_rs2_mem, dut.ex_fwd_rs2_wb, dut.u_ex.ex_rs2);
        ex_line("rs3", dut.ex_fwd_rs3_mem, dut.ex_fwd_rs3_wb, dut.u_ex.ex_rs3);
        if (dut.ex_write_en) begin
            if (dut.ex_is_mul) begin
                $fdisplay(fd, "    multiplying, result comes in MEM");
            end else if (dut.ex_is_load) begin
                $fdisplay(fd, "    reading line %0d, it comes out in MEM", dut.ex_addr);
            end else begin
                $fdisplay(fd, "    result=%s dest=$%0d", hx(dut.ex_alu_result), dut.ex_dest_reg);
            end
        end
        if (dut.ex_is_branch) begin
            $fdisplay(fd, "    predicted taken=%b, taken=%b", dut.ex_pred, dut.ex_taken);
            if (dut.redirect) begin
                $fdisplay(fd, "    wrong, fetch goes to pc=%0d instead", dut.redirect_pc);
            end
        end
        stage_line("MEM", dut.mem_valid, dut.mem_pc, dut.mem_instr);
        if (dut.mem_fwd_acc) begin
            $fdisplay(fd, "    accumulator from WB = %s", hx(dut.u_mem.acc_in));
        end
        if (dut.mem_fwd_line) begin
            $fdisplay(fd, "    line %0d was stored right ahead, taken from WB", dut.mem_addr);
        end
        if (dut.mem_is_store) begin
            if (dut.mem_fwd_store) begin
                $fdisplay(fd, "    value to store from WB");
            end
            $fdisplay(fd, "    storing line %0d = %s", dut.mem_addr, hx(dut.mem_result));
        end
        if (dut.mem_write_en) begin
            $fdisplay(fd, "    result=%s dest=$%0d", hx(dut.mem_result), dut.mem_dest_reg);
        end
        stage_line("WB ", dut.wb_valid, dut.wb_pc, dut.wb_instr);
        if (dut.wb_write_en) begin
            $fdisplay(fd, "    writes $%0d = %s", dut.wb_dest_reg, hx(dut.wb_result));
        end
        $fdisplay(fd, "");
    endtask

    //terminate if a file DNE
    task automatic need_file(input string file);
        int chk;
        chk = $fopen(file, "r");
        if (chk == 0) begin
            $fatal(1, "Cannot open %s, is it added as a simulation source", file);
        end
        $fclose(chk);
    endtask

    //one of the counters against the reference model
    task automatic check_count(input string what, input int got, input int exp);
        if (got != exp) begin
            errors++;
            $display("WRONG %s got %0d exp %0d", what, got, exp);
        end
    endtask

    //load, run and check one program
    task automatic run_prog(input int p);
        logic [127:0] got;
        string name;

        name = PROGS[p];
        need_file({name, ".mem"});
        need_file({name, "_exp.mem"});
        if (HAS_DATA[p] != 0) begin
            need_file({name, "_data.mem"});
            need_file({name, "_data_exp.mem"});
        end

        //HALT everywhere first, then the program over it
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            prog[k] = HALT_INSTR;
        end
        $readmemb({name, ".mem"}, prog);
        $readmemh({name, "_exp.mem"}, exp_regs);

        //the data files only list the lines that are not 0
        for (int k = 0; k < DMEM_DEPTH; k++) begin
            data[k] = '0;
            exp_data[k] = '0;
        end
        if (HAS_DATA[p] != 0) begin
            $readmemh({name, "_data.mem"}, data);
            $readmemh({name, "_data_exp.mem"}, exp_data);
        end

        fd = $fopen({name, "_results.txt"}, "w");
        $fdisplay(fd, "Results for %s", name);
        $fdisplay(fd, "");

        //load both memories in reset, that is way more than the 32 edges the reg file needs
        rst = 1'b1;
        load_en = 1'b1;
        for (int k = 0; k < IMEM_DEPTH; k++) begin
            load_addr = k[PC_W-1:0];
            load_instr = prog[k];
            @(negedge clk);
        end
        load_en = 1'b0;
        data_load_en = 1'b1;
        for (int k = 0; k < DMEM_DEPTH; k++) begin
            data_load_addr = k[DADDR_W-1:0];
            data_load_line = data[k];
            @(negedge clk);
        end
        data_load_en = 1'b0;
        rst = 1'b0;

        //execute until HALT gets to WB
        while (!halted) begin
            if (EXP_CYCLES[p] <= LOG_CYCLES) begin
                log_cycle();
            end
            if (cycles == 2 * EXP_CYCLES[p]) begin //safety measure in case I am stupid
                $fatal(1, "%s did not halt after %0d cycles, twice what it should take", name, cycles);
            end
            @(negedge clk);
        end

        //compare all registers, report every mismatch from exp val
        errors = 0;
        $fdisplay(fd, "==== Final registers ====");
        for (int n = 0; n < 32; n++) begin
            got = dut.u_id.u_rf.regs[n];
            if (got !== exp_regs[n]) begin
                errors++;
                $display("MISMATCH $%0d got %s exp %s", n, hx(got), hx(exp_regs[n]));
                $fdisplay(fd, "$%0d %s  MISMATCH, expected %s", n, hx(got), hx(exp_regs[n]));
            end else begin
                $fdisplay(fd, "$%0d %s", n, hx(got));
            end
        end

        //and all of the data memory the way the PC reads it, only list the lines that are not 0
        $fdisplay(fd, "==== Final data memory ====");
        for (int k = 0; k < DMEM_DEPTH; k++) begin
            data_load_addr = k[DADDR_W-1:0];
            @(negedge clk);
            got = data_read_line;
            if (got !== exp_data[k]) begin
                errors++;
                $display("MISMATCH line %0d got %s exp %s", k, hx(got), hx(exp_data[k]));
                $fdisplay(fd, "%0d %s  MISMATCH, expected %s", k, hx(got), hx(exp_data[k]));
            end else if (got != 128'd0) begin
                $fdisplay(fd, "%0d %s", k, hx(got));
            end
        end

        check_count("CYCLES", cycles, EXP_CYCLES[p]);
        check_count("STALLS", stalls, EXP_STALLS[p]);
        check_count("BRANCHES", branches, EXP_BRANCHES[p]);
        check_count("MISPREDICTS", mispredicts, EXP_MISPREDICTS[p]);

        //every cycle has to be an instruction, a stall, one lost to a wrong prediction or the 4 to fill the pipeline
        if (cycles != retired + stalls + mispredicts + 4) begin
            errors++;
            $display("CYCLES DO NOT ADD UP: %0d cycles, %0d retired, %0d stalls, %0d mispredicts",
                     cycles, retired, stalls, mispredicts);
        end

        $fdisplay(fd, "%0d cycles, %0d retired, %0d stalls, %0d branches, %0d mispredicts", cycles, retired, stalls,
                  branches, mispredicts);
        $fdisplay(fd, "%s: %0d errors", (errors == 0) ? "PASS" : "FAIL", errors);
        $fclose(fd);

        $display("%s %-18s %0d cycles, %0d retired, %0d stalls, %0d branches, %0d mispredicts, %0d errors",
                 (errors == 0) ? "PASS" : "FAIL", name, cycles, retired, stalls, branches, mispredicts, errors);
        if (errors != 0) begin
            bad_progs++;
        end
    endtask

    initial begin
        rst = 1'b1;
        load_en = 1'b0;
        load_addr = '0;
        load_instr = '0;
        data_load_en = 1'b0;
        data_load_addr = '0;
        data_load_line = '0;
        bad_progs = 0;
        @(negedge clk);

        for (int p = 0; p < NUM_PROGS; p++) begin
            run_prog(p);
        end

        //final summary
        $display("------------------------------------------------");
        $display("%0d programs, %0d failed -> %s", NUM_PROGS, bad_progs, (bad_progs == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule