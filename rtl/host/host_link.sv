`timescale 1ns / 1ps

//turns the bytes from the PC into reads and writes on a simple 32bit bus
//from the PC: A5, {write, tag}, address (2), number of words (2), data if it is a write, crc (2)
//answer:      5A, {write, tag}, data if it was a read, crc (2)
//the low byte comes first everywhere but in the crc, and the crc covers everything between the first byte and itself
//nothing happens until the whole message is here and its crc is right
//a broken message gets no answer, the PC notices that and sends it again
module host_link import board_params_pkg::*, host_bus_pkg::*; #(parameter int GAP = CLK_HZ / 100)(
    input logic clk, rst,

    //bytes
    input logic [7:0] rx_data,
    input logic rx_valid,
    output logic [7:0] tx_data,
    output logic tx_valid,
    input logic tx_ready,

    //bus, a write takes 1 cycle and a read is finished when bus_rvalid comes back
    output logic [BUS_W-1:0] bus_addr,
    output logic bus_we, bus_re,
    output logic [31:0] bus_wdata,
    input logic [31:0] bus_rdata,
    input logic bus_rvalid
);
    localparam int GAP_W = $clog2(GAP);

    //the first 4 take a message, WRITE does it, the last 4 answer
    typedef enum logic [3:0] {WAITING, HEADER, DATA, CHECK, WRITE, ANSWER, LOAD, SEND, FINISH} state_t;
    state_t state;

    logic [2:0] pos; // byte inside of the header, word or crc
    logic [MSG_W:0] index; // word inside of the message
    logic last;

    logic [39:0] header;
    logic [15:0] count;
    logic writes, reads; // 0 words is neither, it only gets an answer

    logic [31:0] word; // the word that is coming in or going out
    logic [31:0] held [0:MSG_WORDS-1]; // data is held here until the crc is checked

    logic [15:0] crc, crc_next;
    logic [7:0] crc_byte;
    logic [7:0] mix;

    logic taking; // in the middle of a message
    logic [GAP_W-1:0] gap; // cycles since the last byte

    assign count = header[39:24];
    assign writes = header[7] && (count != 16'd0);
    assign reads = ~header[7] && (count != 16'd0);
    assign last = (16'(index) + 16'd1 == count);

    assign taking = (state == HEADER) || (state == DATA) || (state == CHECK);

    //CRC-16, polynomial 1021. a message with its crc behind it comes out as 0
    assign crc_byte = taking ? rx_data : tx_data;
    assign mix = crc[15:8] ^ crc_byte ^ ((crc[15:8] ^ crc_byte) >> 4);
    assign crc_next = {crc[7:0], 8'd0} ^ {mix[3:0], 12'd0} ^ {3'd0, mix, 5'd0} ^ {8'd0, mix};

    always_ff @(posedge clk) begin
        if (state == WAITING || (state == ANSWER && pos == 3'd0)) begin
            crc <= 16'hFFFF;
        end else if ((taking && rx_valid) || (tx_valid && tx_ready)) begin
            crc <= crc_next;
        end
    end

    //sending the first half of the crc moves the second half up
    assign tx_valid = (state == ANSWER) || (state == SEND) || (state == FINISH);
    always_comb begin
        case (state)
            ANSWER: tx_data = (pos == 3'd0) ? 8'h5A : header[7:0];
            SEND: tx_data = word[7:0];
            default: tx_data = crc[15:8];
        endcase
    end

    //wdata is one cycle behind index and so are we and the address
    always_ff @(posedge clk) begin
        if (state == DATA && rx_valid && pos == 3'd3) begin
            held[index[MSG_W-1:0]] <= {rx_data, word[31:8]};
        end
        bus_wdata <= held[index[MSG_W-1:0]];
    end

    always_ff @(posedge clk) begin
        bus_addr <= header[23:8] + BUS_W'(index);
        bus_we <= (state == WRITE) && ~rst;
        bus_re <= (state == LOAD) && (pos == 3'd0) && ~rst;
    end

    //a byte got lost if nothing comes for a while in the middle of a message
    always_ff @(posedge clk) begin
        if (~taking || rx_valid) begin
            gap <= '0;
        end else begin
            gap <= gap + 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (rst || (taking && gap == GAP_W'(GAP - 1))) begin
            state <= WAITING;
        end else begin
            case (state)
                WAITING: begin
                    pos <= 3'd0;
                    index <= '0;
                    if (rx_valid && rx_data == 8'hA5) begin
                        state <= HEADER;
                    end
                end

                HEADER: begin
                    //bytes are many cycles apart, so there is time to look at the finished header
                    if (pos == 3'd5) begin
                        pos <= 3'd0;
                        state <= writes ? DATA : CHECK;
                    end else if (rx_valid) begin
                        header <= {rx_data, header[39:8]};
                        pos <= pos + 3'd1;
                    end
                end

                DATA: if (rx_valid) begin
                    word <= {rx_data, word[31:8]};
                    pos <= pos + 3'd1;
                    if (pos == 3'd3) begin
                        pos <= 3'd0;
                        index <= last ? '0 : index + 1'b1;
                        state <= last ? CHECK : DATA;
                    end
                end

                CHECK: if (rx_valid) begin
                    pos <= pos + 3'd1;
                    if (pos == 3'd1) begin
                        pos <= 3'd0;
                        if (crc_next != 16'd0) begin
                            state <= WAITING;
                        end else begin
                            state <= writes ? WRITE : ANSWER;
                        end
                    end
                end

                WRITE: begin
                    index <= last ? '0 : index + 1'b1;
                    state <= last ? ANSWER : WRITE;
                end

                ANSWER: if (tx_ready) begin
                    pos <= pos + 3'd1;
                    if (pos == 3'd1) begin
                        pos <= 3'd0;
                        state <= reads ? LOAD : FINISH;
                    end
                end

                LOAD: begin
                    pos <= 3'd1; // only ask once
                    if (bus_rvalid) begin
                        word <= bus_rdata;
                        pos <= 3'd0;
                        state <= SEND;
                    end
                end

                SEND: if (tx_ready) begin
                    word <= {8'd0, word[31:8]};
                    pos <= pos + 3'd1;
                    if (pos == 3'd3) begin
                        pos <= 3'd0;
                        index <= index + 1'b1;
                        state <= last ? FINISH : LOAD;
                    end
                end

                FINISH: if (tx_ready) begin
                    pos <= pos + 3'd1;
                    if (pos == 3'd1) begin
                        state <= WAITING;
                    end
                end

                default: state <= WAITING;
            endcase
        end
    end
endmodule
