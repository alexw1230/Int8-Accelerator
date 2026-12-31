`timescale 1ns / 1ps

//every op that finishes in EX, the multiplies go through mul_unit and acc_unit
//ADDI and RDCNT come in as scalar, they are worked out in ex_stage
module ex_alu import alu_pkg::*;(
    input logic [24:0] instruction,
    input logic [127:0] rs1,
    input logic [127:0] rs2,
    input logic use_scalar,
    input logic [31:0] scalar,
    output logic [127:0] rd
);
    logic [127:0] other; // everything but MAXWS and MINWS
    logic is_minmax, is_min;
    logic [3:0] bigger, pick_rs1;

    always_comb begin
        //default vals
        other = '0;

        //format instruction[24:23]
        //0x  -> LI
        //11  -> R3
        casez (instruction[24:23])
            2'b0?: begin // LI
                other = rs1; // start from the old rd value

                case (instruction[23:21]) // overwrite halfword
                    3'd0: other[15:0] = instruction[20:5];
                    3'd1: other[31:16] = instruction[20:5];
                    3'd2: other[47:32] = instruction[20:5];
                    3'd3: other[63:48] = instruction[20:5];
                    3'd4: other[79:64] = instruction[20:5];
                    3'd5: other[95:80] = instruction[20:5];
                    3'd6: other[111:96] = instruction[20:5];
                    3'd7: other[127:112] = instruction[20:5];
                endcase
            end

            2'b11: begin // R3
                // opcode = instruction[22:15] but we only care abt the low 4 bits [18:15]
                case (instruction[18:15])
                    4'b0001: begin // ABSDB
                        // split into bytes |a-b|
                        other[7:0] = absdiff_u8(rs1[7:0], rs2[7:0]);
                        other[15:8] = absdiff_u8(rs1[15:8], rs2[15:8]);
                        other[23:16] = absdiff_u8(rs1[23:16], rs2[23:16]);
                        other[31:24] = absdiff_u8(rs1[31:24], rs2[31:24]);
                        other[39:32] = absdiff_u8(rs1[39:32], rs2[39:32]);
                        other[47:40] = absdiff_u8(rs1[47:40], rs2[47:40]);
                        other[55:48] = absdiff_u8(rs1[55:48], rs2[55:48]);
                        other[63:56] = absdiff_u8(rs1[63:56], rs2[63:56]);
                        other[71:64] = absdiff_u8(rs1[71:64], rs2[71:64]);
                        other[79:72] = absdiff_u8(rs1[79:72], rs2[79:72]);
                        other[87:80] = absdiff_u8(rs1[87:80], rs2[87:80]);
                        other[95:88] = absdiff_u8(rs1[95:88], rs2[95:88]);
                        other[103:96] = absdiff_u8(rs1[103:96], rs2[103:96]);
                        other[111:104] = absdiff_u8(rs1[111:104], rs2[111:104]);
                        other[119:112] = absdiff_u8(rs1[119:112], rs2[119:112]);
                        other[127:120] = absdiff_u8(rs1[127:120], rs2[127:120]);
                    end
                    4'b0010: begin // AU: add word unsigned
                        //rd = rs1 + rs2, carry out of the lane dropped
                        other[31:0] = rs1[31:0] + rs2[31:0];
                        other[63:32] = rs1[63:32] + rs2[63:32];
                        other[95:64] = rs1[95:64] + rs2[95:64];
                        other[127:96] = rs1[127:96] + rs2[127:96];
                    end
                    4'b0011: begin // CNT1W: count ones in words
                        other[31:0] = count32(rs1[31:0]);
                        other[63:32] = count32(rs1[63:32]);
                        other[95:64] = count32(rs1[95:64]);
                        other[127:96] = count32(rs1[127:96]);
                    end

                    4'b0100: begin // AHS: add halfword saturated (signed)
                        other[15:0] = add_sat16(rs1[15:0], rs2[15:0]);
                        other[31:16] = add_sat16(rs1[31:16], rs2[31:16]);
                        other[47:32] = add_sat16(rs1[47:32], rs2[47:32]);
                        other[63:48] = add_sat16(rs1[63:48], rs2[63:48]);
                        other[79:64] = add_sat16(rs1[79:64], rs2[79:64]);
                        other[95:80] = add_sat16(rs1[95:80], rs2[95:80]);
                        other[111:96] = add_sat16(rs1[111:96], rs2[111:96]);
                        other[127:112] = add_sat16(rs1[127:112], rs2[127:112]);
                    end
                    4'b0101: begin // AND: and
                        other = rs1 & rs2;
                    end
                    4'b0110: begin // BCW: broadcast word
                        other = {4{rs1[31:0]}};
                    end
                    4'b1011: begin // OR: or
                        other = rs1 | rs2;
                    end
                    4'b1100: begin // CNTLZ: count leading zeros
                        //count leading 0s in words
                        other[31:0] = clz32(rs1[31:0]);
                        other[63:32] = clz32(rs1[63:32]);
                        other[95:64] = clz32(rs1[95:64]);
                        other[127:96] = clz32(rs1[127:96]);
                    end
                    4'b1101: begin // ROTW: rotate bits in words
                        //rotate right by low 5 in rs2
                        other[31:0] = rotr32(rs1[31:0], rs2[4:0]);
                        other[63:32] = rotr32(rs1[63:32], rs2[36:32]);
                        other[95:64] = rotr32(rs1[95:64], rs2[68:64]);
                        other[127:96] = rotr32(rs1[127:96], rs2[100:96]);
                    end
                    4'b1110: begin // SFWU: subtract from word unsigned
                        //wraparound
                        // other = rs2 - rs1
                        // borrow out of the lane is dropped, so 0 - 1 = FFFF_FFFF
                        other[31:0] = rs2[31:0] - rs1[31:0];
                        other[63:32] = rs2[63:32] - rs1[63:32];
                        other[95:64] = rs2[95:64] - rs1[95:64];
                        other[127:96] = rs2[127:96] - rs1[127:96];
                    end
                    4'b1111: begin // SFHS: subtract from halfword saturated (signed)
                        other[15:0] = sub_sat16(rs2[15:0], rs1[15:0]);
                        other[31:16] = sub_sat16(rs2[31:16], rs1[31:16]);
                        other[47:32] = sub_sat16(rs2[47:32], rs1[47:32]);
                        other[63:48] = sub_sat16(rs2[63:48], rs1[63:48]);
                        other[79:64] = sub_sat16(rs2[79:64], rs1[79:64]);
                        other[95:80] = sub_sat16(rs2[95:80], rs1[95:80]);
                        other[111:96] = sub_sat16(rs2[111:96], rs1[111:96]);
                        other[127:112] = sub_sat16(rs2[127:112], rs1[127:112]);
                    end
                    default: begin // NOP, MLHU, MLHCU, and MAXWS and MINWS are below
                    end
                endcase
            end

            default: begin // R4
            end
        endcase

        //only word 0, the rest is cleared
        if (use_scalar) begin
            other = {96'd0, scalar};
        end
    end

    //MAXWS: max signed word, MINWS: minimum signed word (opcode xxxx1000)
    //the compare is the slowest thing in here, so its answer goes into the very last mux
    assign is_minmax = ~use_scalar && (instruction[24:23] == 2'b11) &&
                       (instruction[18:15] == 4'b0111 || instruction[18:15] == 4'b1000);
    assign is_min = instruction[18];
    assign bigger[0] = $signed(rs1[31:0]) > $signed(rs2[31:0]);
    assign bigger[1] = $signed(rs1[63:32]) > $signed(rs2[63:32]);
    assign bigger[2] = $signed(rs1[95:64]) > $signed(rs2[95:64]);
    assign bigger[3] = $signed(rs1[127:96]) > $signed(rs2[127:96]);
    assign pick_rs1 = bigger ^ {4{is_min}};

    assign rd[31:0] = is_minmax ? (pick_rs1[0] ? rs1[31:0] : rs2[31:0]) : other[31:0];
    assign rd[63:32] = is_minmax ? (pick_rs1[1] ? rs1[63:32] : rs2[63:32]) : other[63:32];
    assign rd[95:64] = is_minmax ? (pick_rs1[2] ? rs1[95:64] : rs2[95:64]) : other[95:64];
    assign rd[127:96] = is_minmax ? (pick_rs1[3] ? rs1[127:96] : rs2[127:96]) : other[127:96];
endmodule
