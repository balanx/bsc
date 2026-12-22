module CompositeStreamTB;
    reg clk = 0, rst_n = 0, valid = 0, ready = 0;
    reg [7:0] x = 0;
    wire can_take, out_valid;
    wire [7:0] out_x;
    mkElastic dut(.CLK(clk), .RST_N(rst_n),
                  .si_valid(valid), .si_ready(can_take), .si_x(x),
                  .so_valid(out_valid), .so_ready(ready), .so_x(out_x));

    // Track accepted tokens and their earliest possible arrival cycle.
    reg [7:0] fifo [0:1];
    integer due [0:1];
    integer count = 0, rd = 0, wr = 0, i;
    integer transfers = 0, stalls = 0;
    reg [15:0] rnd = 16'hace1;
    reg pop, push;
    initial begin
        #1 clk = 1;
        #1 clk = 0;
        rst_n = 1;
        for (i = 0; i < 4101; i = i + 1) begin
            // Fill both stages, exercise backpressure, then drain.
            if (!valid && i < 4096) valid = (i < 6) || rnd[3];
            ready = (i >= 4096) || (i >= 6 && rnd[7]);
            #1;
            if (can_take !== (count < 2 || ready))
                $fatal(1, "ready mismatch at cycle %0d", i);
            if (out_valid !== (count != 0 && due[rd] <= i))
                $fatal(1, "valid mismatch at cycle %0d", i);
            if (out_valid && out_x !== fifo[rd])
                $fatal(1, "data mismatch at cycle %0d", i);
            if (out_valid && !ready) stalls = stalls + 1;
            pop = out_valid && ready;
            push = valid && can_take;
            if (pop) begin
                count = count - 1;
                rd = 1 - rd;
                transfers = transfers + 1;
            end
            if (push) begin
                fifo[wr] = x;
                due[wr] = i + 2;
                wr = 1 - wr;
                count = count + 1;
            end
            #1 clk = 1;
            #1 clk = 0;
            if (push) begin
                x = x + 8'd1;
                valid = 0;
            end
            rnd = {rnd[14:0], rnd[15] ^ rnd[13] ^ rnd[12] ^ rnd[10]};
        end
        if (count != 0 || valid || transfers < 500 || stalls < 100)
            $fatal(1, "failed to drain or exercise backpressure");
        $display("PASS CompositeStreamTB (%0d transfers, %0d stalls)", transfers, stalls);
        $finish;
    end
endmodule
