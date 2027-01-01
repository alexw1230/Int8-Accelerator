`timescale 1ns / 1ps

module mm_system_tb;

    //what the PC sends in each one is in NAME_send.mem, and what it should get back in NAME_answer_exp.mem
    //in both, 0xx is a byte and 100 is where the PC waits for its answer
    //101 in the first one waits until the program is done
    //writes everything that came back to NAME_answer.txt
    //the matrix ones and the digits come from host.py --record, and host.py --check reads the answers
    localparam int NUM_SESSIONS = 5;
    string SESSIONS [0:NUM_SESSIONS-1] = '{"session_int8", "session_errors", "mm_int8_32x32x32", "mm_tuned_32x32x32", "mlp_32"};

    localparam int CLKS = 25; // 4 Mbaud, 1 Mbaud takes 4 times as long to simulate
    localparam int GAP = 5000; // the real one is 10 ms
    localparam int NO_ANSWER = 10000; // cycles until the PC gives up, longer than GAP
    localparam int LONGEST = 200000; // cycles a program can take
    localparam int MAX_BYTES = 65536;
    localparam logic [11:0] WAIT_ANSWER = 12'h100;
    localparam logic [11:0] WAIT_DONE = 12'h101;
    localparam logic [11:0] NOTHING = 12'hFFF; // behind the end of the file

    logic clk;
    logic rst;
    logic rx, tx;
    logic running, done;

    mm_system #(.CLKS(CLKS), .GAP(GAP)) dut (
        .clk(clk), .rst(rst),
        .rx(rx), .tx(tx),
        .running(running), .done(done)
    );

    //10ns clock
    initial clk = 1'b0;
    always #5 clk = ~clk;

    logic [11:0] to_send [0:MAX_BYTES-1];
    logic [11:0] exp [0:MAX_BYTES-1];

    //what came back since the last wait
    logic [7:0] answer [$];
    logic [7:0] pc_byte;
    int quiet; // cycles since the last byte

    always @(posedge clk) begin
        quiet <= quiet + 1;
    end

    //the LEDs, never both on and each one has to come on once
    logic seen_running, seen_done, seen_both;

    always @(negedge clk) begin
        seen_running <= ~rst && (seen_running || running);
        seen_done <= ~rst && (seen_done || done);
        seen_both <= ~rst && (seen_both || (running && done));
    end

    //what the PC does, wait for the start bit and read every bit in its middle
    always begin
        @(negedge tx);
        repeat (CLKS / 2) begin
            @(posedge clk);
        end
        for (int i = 0; i < 8; i++) begin
            repeat (CLKS) begin
                @(posedge clk);
            end
            pc_byte[i] = tx;
        end
        repeat (CLKS) begin
            @(posedge clk);
        end
        answer.push_back(pc_byte);
        quiet <= 0;
    end

    task automatic send(input logic [7:0] value);
        logic [9:0] bits;

        bits = {1'b1, value, 1'b0};
        for (int i = 0; i < 10; i++) begin
            rx = bits[i];
            repeat (CLKS) begin
                @(negedge clk);
            end
        end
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

    //counters
    int bad_sessions;

    //play one session from start to end and compare every answer
    task automatic run_session(input string name);
        int errors, answers, bytes, waited, n, fd;
        logic ok;

        need_file({name, "_send.mem"});
        need_file({name, "_answer_exp.mem"});
        for (int k = 0; k < MAX_BYTES; k++) begin
            to_send[k] = NOTHING;
            exp[k] = NOTHING;
        end
        $readmemh({name, "_send.mem"}, to_send);
        $readmemh({name, "_answer_exp.mem"}, exp);
        fd = $fopen({name, "_answer.txt"}, "w");

        rst = 1'b1;
        rx = 1'b1;
        repeat (4) begin
            @(negedge clk);
        end
        rst = 1'b0;

        errors = 0;
        answers = 0;
        bytes = 0;
        n = 0; // where we are in exp
        for (int k = 0; to_send[k] != NOTHING; k++) begin
            if (to_send[k] == WAIT_ANSWER) begin
                //an answer is over when no byte came for a while
                quiet = 0;
                while (quiet < ((answer.size() == 0) ? NO_ANSWER : 40 * CLKS)) begin
                    @(negedge clk);
                end

                //the expected one goes up to the next 100
                ok = 1'b1;
                foreach (answer[i]) begin
                    $fdisplay(fd, "%h", answer[i]);
                    ok = ok && (exp[n] === {4'h0, answer[i]});
                    n += int'(ok);
                end
                $fdisplay(fd, "100");
                if (!ok || exp[n] != WAIT_ANSWER) begin
                    errors++;
                    $display("WRONG answer %0d of %s, %0d bytes", answers, name, answer.size());
                end
                while (exp[n] != WAIT_ANSWER && exp[n] != NOTHING) begin
                    n++;
                end
                n++;
                answers++;
                bytes += answer.size();
                answer.delete();
            end else if (to_send[k] == WAIT_DONE) begin
                waited = 0;
                while (!done) begin
                    waited++;
                    if (waited == LONGEST) begin
                        $fatal(1, "%s: the program is not done after %0d cycles", name, LONGEST);
                    end
                    @(negedge clk);
                end
            end else begin
                send(to_send[k][7:0]);
            end
        end
        if (exp[n] != NOTHING) begin
            errors++;
            $display("MISSING answers in %s, only %0d came", name, answers);
        end
        if (!seen_running || !seen_done || seen_both) begin
            errors++;
            $display("WRONG LEDs in %s, seen running=%b done=%b both=%b", name, seen_running, seen_done, seen_both);
        end
        $fclose(fd);

        $display("%s %-16s %0d answers, %0d bytes, %0d errors", (errors == 0) ? "PASS" : "FAIL", name, answers, bytes, errors);
        if (errors != 0) begin
            bad_sessions++;
        end
    endtask

    initial begin
        bad_sessions = 0;
        quiet = 0;
        for (int s = 0; s < NUM_SESSIONS; s++) begin
            run_session(SESSIONS[s]);
        end

        //final summary
        $display("------------------------------------------------");
        $display("%0d sessions, %0d failed -> %s", NUM_SESSIONS, bad_sessions, (bad_sessions == 0) ? "ALL PASSED" : "FAILURES");
        $display("------------------------------------------------");
        $finish;
    end

endmodule