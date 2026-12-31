`timescale 1ns / 1ps

//the processor with its connection to the PC, everything that does not depend on the board
//uart -> host_link -> host_ctrl -> mm_core
//instances and wires only
module mm_system import board_params_pkg::*, core_params_pkg::*, host_bus_pkg::*; #(
    parameter int CLKS = CLKS_PER_BIT,
    parameter int GAP = CLK_HZ / 100
)(
    input logic clk, rst,
    input logic rx,
    output logic tx,
    output logic running, done // for LEDs
);
    //BYTES
    logic [7:0] rx_data, tx_data;
    logic rx_valid, tx_valid, tx_ready;

    //BUS
    logic [BUS_W-1:0] bus_addr;
    logic bus_we, bus_re, bus_rvalid;
    logic [31:0] bus_wdata, bus_rdata;

    //CORE
    logic core_rst, halted;
    logic load_en;
    logic [PC_W-1:0] load_addr;
    logic [31:0] load_instr;
    logic data_load_en;
    logic [DADDR_W-1:0] data_load_addr;
    logic [127:0] data_load_line, data_read_line;
    logic [31:0] cycles, retired, stalls, branches, mispredicts;

    assign running = ~core_rst && ~halted;
    assign done = ~core_rst && halted;

    uart_rx #(.CLKS(CLKS)) u_rx (
        .clk(clk), .rst(rst),
        .rx(rx),
        .data(rx_data), .valid(rx_valid)
    );

    uart_tx #(.CLKS(CLKS)) u_tx (
        .clk(clk), .rst(rst),
        .data(tx_data), .valid(tx_valid), .ready(tx_ready),
        .tx(tx)
    );

    host_link #(.GAP(GAP)) u_link (
        .clk(clk), .rst(rst),
        .rx_data(rx_data), .rx_valid(rx_valid),
        .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready),
        .bus_addr(bus_addr), .bus_we(bus_we), .bus_re(bus_re),
        .bus_wdata(bus_wdata), .bus_rdata(bus_rdata), .bus_rvalid(bus_rvalid)
    );

    host_ctrl u_ctrl (
        .clk(clk), .rst(rst),
        .bus_addr(bus_addr), .bus_we(bus_we), .bus_re(bus_re),
        .bus_wdata(bus_wdata), .bus_rdata(bus_rdata), .bus_rvalid(bus_rvalid),
        .core_rst(core_rst),
        .load_en(load_en), .load_addr(load_addr), .load_instr(load_instr),
        .data_load_en(data_load_en), .data_load_addr(data_load_addr), .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .halted(halted), .cycles(cycles), .retired(retired), .stalls(stalls),
        .branches(branches), .mispredicts(mispredicts)
    );

    mm_core u_core (
        .clk(clk), .rst(core_rst),
        .load_en(load_en), .load_addr(load_addr), .load_instr(load_instr),
        .data_load_en(data_load_en), .data_load_addr(data_load_addr), .data_load_line(data_load_line),
        .data_read_line(data_read_line),
        .halted(halted), .cycles(cycles), .retired(retired), .stalls(stalls),
        .branches(branches), .mispredicts(mispredicts)
    );
endmodule
