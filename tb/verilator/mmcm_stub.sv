`timescale 1ns / 1ps
//stand-ins for the two Xilinx blocks in clock_gen, only for Verilator, Vivado has its own models
module BUFG(
    input logic I,
    output logic O
);
    assign O = I;
endmodule

//measures CLKIN1 and makes CLKOUT0 out of it, the way the parameters say
module MMCME2_BASE #(
    parameter real CLKIN1_PERIOD = 0.0,
    parameter real CLKFBOUT_MULT_F = 5.0,
    parameter real CLKOUT0_DIVIDE_F = 1.0
)(
    input logic CLKIN1, CLKFBIN, PWRDWN, RST,
    output logic CLKFBOUT, CLKOUT0, LOCKED
);
    realtime period;

    assign CLKFBOUT = CLKIN1;

    initial begin
        CLKOUT0 = 1'b0;
        LOCKED = 1'b0;
        @(posedge CLKIN1);
        period = $realtime;
        repeat (100) begin
            @(posedge CLKIN1);
        end
        period = ($realtime - period) / 100.0;
        fork
            forever begin
                #(period * CLKOUT0_DIVIDE_F / CLKFBOUT_MULT_F / 2.0);
                CLKOUT0 = ~CLKOUT0;
            end
            begin
                #500;
                LOCKED = 1'b1;
            end
        join
    end
endmodule
