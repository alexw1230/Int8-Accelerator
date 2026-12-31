`timescale 1ns / 1ps

//Various Helper Functions
package alu_pkg;

    //sat32(acc + prod), or acc - prod if sub
    //acc - prod is the same as ~(~acc + prod), so one adder does both
    function automatic logic [31:0] acc_sat32(
        input logic [31:0] acc,
        input logic [31:0] prod,
        input logic sub
    );
        logic [32:0] sum;

        sum = ({acc[31], acc} ^ {33{sub}}) + {prod[31], prod};
        sum = sum ^ {33{sub}};
        if (sum[32] != sum[31]) begin
            return sum[32] ? 32'h8000_0000 : 32'h7FFF_FFFF;
        end
        return sum[31:0];
    endfunction

    //same for 64 bits, the product comes in three pieces from mul_unit, outer + (mid_a + mid_b) * 2^17
    function automatic logic [63:0] acc_sat64(
        input logic [63:0] acc,
        input logic [63:0] outer,
        input logic [33:0] mid_a,
        input logic [33:0] mid_b,
        input logic sub
    );
        logic [64:0] sum;

        sum = ({acc[63], acc} ^ {65{sub}}) + {outer[63], outer} +
              {{14{mid_a[33]}}, mid_a, 17'd0} + {{14{mid_b[33]}}, mid_b, 17'd0};
        sum = sum ^ {65{sub}};
        if (sum[64] != sum[63]) begin
            return sum[64] ? 64'h8000_0000_0000_0000 : 64'h7FFF_FFFF_FFFF_FFFF;
        end
        return sum[63:0];
    endfunction

    //sat32(acc + 4 products of two signed bytes)
    function automatic logic [31:0] acc_dot32(
        input logic [31:0] acc,
        input logic [63:0] prods    // 4 x 16bit
    );
        logic [32:0] sum;

        sum = {acc[31], acc} +
              {{17{prods[15]}}, prods[15:0]} + {{17{prods[31]}}, prods[31:16]} +
              {{17{prods[47]}}, prods[47:32]} + {{17{prods[63]}}, prods[63:48]};
        if (sum[32] != sum[31]) begin
            return sum[32] ? 32'h8000_0000 : 32'h7FFF_FFFF;
        end
        return sum[31:0];
    endfunction

    //one word out of a register
    function automatic logic [31:0] pick_word(
        input logic [127:0] x,
        input logic [1:0] n
    );
        case (n)
            2'd0: return x[31:0];
            2'd1: return x[63:32];
            2'd2: return x[95:64];
            2'd3: return x[127:96];
        endcase
    endfunction

    //abs diff unsigned
    function automatic logic [7:0] absdiff_u8(
        input logic [7:0] a,        // rs1 byte
        input logic [7:0] b         // rs2 byte
    );
        if (a >= b)
            return a - b;
        else
            return b - a;
    endfunction

    //count 1s
    function automatic logic [31:0] count32(
        input logic [31:0] x        // rs1 word
    );
        return $countones(x);
    endfunction

    //sat16(a + b), signed
    function automatic logic [15:0] add_sat16(
        input logic [15:0] a,       // rs1 half
        input logic [15:0] b        // rs2 half
    );
        logic [16:0] sum;

        sum = {a[15], a} + {b[15], b};

        if (sum[16] != sum[15])
            return sum[16] ? 16'h8000 : 16'h7FFF;
        else
            return sum[15:0];
    endfunction

    //count leading zeroes (binary search since there isnt a built in for this)
    function automatic logic [31:0] clz32(
        input logic [31:0] x        // rs1 word
    );
        logic [31:0] v;
        logic [5:0]  n;

        if (x == 32'd0)
            return 32'd32;

        v = x;
        n = 6'd0;
        if (v[31:16] == 16'd0) begin n = n + 6'd16; v = v << 16; end
        if (v[31:24] ==  8'd0) begin n = n + 6'd8;  v = v << 8;  end
        if (v[31:28] ==  4'd0) begin n = n + 6'd4;  v = v << 4;  end
        if (v[31:30] ==  2'd0) begin n = n + 6'd2;  v = v << 2;  end
        if (v[31]    ==  1'b0) begin n = n + 6'd1;               end
        return {26'd0, n};
    endfunction

    //rotate right by s
    function automatic logic [31:0] rotr32(
        input logic [31:0] x,       // word
        input logic [4:0]  s        // rotate val
    );
        return (x >> s) | (x << (6'd32 - s));   // s = 0: x << 32 is 0
    endfunction

    //sat16(a - b), signed; called as sub_sat16(rs2, rs1)
    function automatic logic [15:0] sub_sat16(
        input logic [15:0] a,       // rs2 half
        input logic [15:0] b        // rs1 half
    );
        logic [16:0] diff;

        diff = {a[15], a} - {b[15], b};

        if (diff[16] != diff[15])
            return diff[16] ? 16'h8000 : 16'h7FFF;
        else
            return diff[15:0];
    endfunction

endpackage
