`timescale 1ns / 1ps

//what the PC can do with the core: load both memories, start, stop, and read the data memory and the counters
//the memories belong to the PC while the core is in reset or halted, writes are ignored while it runs
module host_ctrl import core_params_pkg::*, host_bus_pkg::*;(
    input logic clk, rst,

    //bus, see host_link
    input logic [BUS_W-1:0] bus_addr,
    input logic bus_we, bus_re,
    input logic [31:0] bus_wdata,
    output logic [31:0] bus_rdata,
    output logic bus_rvalid,

    //core
    output logic core_rst,
    output logic load_en,
    output logic [PC_W-1:0] load_addr,
    output logic [31:0] load_instr,
    output logic data_load_en,
    output logic [DADDR_W-1:0] data_load_addr,
    output logic [127:0] data_load_line,
    input logic [127:0] data_read_line, // comes one cycle after data_load_addr
    input logic halted,
    input logic [31:0] cycles, retired, stalls, branches, mispredicts
);
    logic [1:0] area;
    logic stopped;

    logic started;
    logic [5:0] hold; // cycles left in reset, the reg file and the predictor need 32 to clear
    logic [15:0] starts; // the PC looks at this if it does not know whether its start got here
    logic done;

    logic [95:0] line; // words 0 to 2 wait here for word 3

    logic reading, read_dmem;
    logic [2:0] read_sel;
    logic [31:0] reg_value;

    assign area = bus_addr[BUS_W-1:BUS_W-2];
    assign stopped = core_rst || halted;

    //START AND STOP
    //halted is still on from the last program until the reset gets there, that is not done
    assign done = started && (hold == 6'd0) && ~core_rst && halted;

    always_ff @(posedge clk) begin
        if (rst) begin
            started <= 1'b0;
            hold <= 6'd0;
            starts <= 16'd0;
        end else if (bus_we && area == AREA_REGS && bus_addr[2:0] == REG_CONTROL) begin
            started <= bus_wdata[0];
            hold <= '1;
            starts <= starts + 16'(bus_wdata[0]);
        end else if (hold != 6'd0) begin
            hold <= hold - 6'd1;
        end
    end

    always_ff @(posedge clk) begin
        core_rst <= rst || ~started || (hold != 6'd0);
    end

    //WRITES
    assign load_en = bus_we && stopped && (area == AREA_IMEM);
    assign load_addr = bus_addr[PC_W-1:0];
    assign load_instr = bus_wdata;

    //a line goes in with its last word, so the PC always sends whole lines
    assign data_load_en = bus_we && stopped && (area == AREA_DMEM) && (bus_addr[1:0] == 2'd3);
    assign data_load_addr = bus_addr[DADDR_W+1:2];
    assign data_load_line = {bus_wdata, line};

    always_ff @(posedge clk) begin
        if (bus_we && area == AREA_DMEM) begin
            line <= {bus_wdata, line[95:32]};
        end
    end

    //READS, the memory needs one cycle and picking the word is the second one
    always_ff @(posedge clk) begin
        reading <= bus_re && ~rst;
        read_dmem <= (area == AREA_DMEM);
        read_sel <= bus_addr[2:0];
    end

    always_comb begin
        case (read_sel)
            REG_CONTROL: reg_value = {starts, 14'd0, started && ~done, done};
            REG_CYCLES: reg_value = cycles;
            REG_RETIRED: reg_value = retired;
            REG_STALLS: reg_value = stalls;
            REG_BRANCHES: reg_value = branches;
            REG_MISPREDICTS: reg_value = mispredicts;
            default: reg_value = {16'(DMEM_DEPTH), 16'(IMEM_DEPTH)}; // REG_SIZES
        endcase
    end

    always_ff @(posedge clk) begin
        bus_rvalid <= reading && ~rst;
        bus_rdata <= read_dmem ? data_read_line[32*read_sel[1:0] +: 32] : reg_value;
    end
endmodule
