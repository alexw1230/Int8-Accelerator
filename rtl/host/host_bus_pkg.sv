`timescale 1ns / 1ps

//sizes and addresses for everything between the serial port and the core
package host_bus_pkg;
    localparam int BUS_W = 16; // address width, one address is one 32bit word

    localparam int MSG_WORDS = 512; // biggest message, fills half a block RAM
    localparam int MSG_W = $clog2(MSG_WORDS);

    //the top 2 address bits, there is room to make both memories 4 times or more bigger
    localparam logic [1:0] AREA_IMEM = 2'd0; // 0000, write only
    localparam logic [1:0] AREA_DMEM = 2'd1; // 4000, 4 words are one line, word 0 first
    localparam logic [1:0] AREA_REGS = 2'd2; // 8000

    //registers, only control can be written
    localparam logic [2:0] REG_CONTROL = 3'd0; // write 1 to start and 0 to stop, reads {starts, 14'b0, running, done}
    localparam logic [2:0] REG_CYCLES = 3'd1;
    localparam logic [2:0] REG_RETIRED = 3'd2;
    localparam logic [2:0] REG_STALLS = 3'd3;
    localparam logic [2:0] REG_BRANCHES = 3'd4;
    localparam logic [2:0] REG_MISPREDICTS = 3'd5;
    localparam logic [2:0] REG_SIZES = 3'd6; // {lines of data memory, instructions}, so the PC knows what it is talking to
endpackage
