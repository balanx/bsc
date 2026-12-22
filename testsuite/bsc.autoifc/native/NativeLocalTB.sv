module NativeLocalTB;
    reg [7:0] a, b;
    reg clk = 0, rst_n = 0, en = 0;
    wire [7:0] sum, result, swapped, reversed, pair, lanes, r;
    wire chosen;
    wire [7:0] parity, gated;
    integer n, i;

    mkNativeAdd adder(.CLK(clk), .a(a), .b(b), .sum(sum));
    mkNativeCount counter(.CLK(clk), .RST_N(rst_n), .en(en), .r(r));
    mkNativeOrder order_test(.CLK(clk), .RST_N(rst_n), .x(a), .y(parity), .z(gated));
    mkNativeParts parts(.CLK(clk), .RST_N(rst_n), .a(a), .sel(b[1:0]),
                        .result(result), .swapped(swapped), .reversed(reversed),
                        .pair(pair), .lanes(lanes), .chosen(chosen));

    task step(input [7:0] expected);
        begin
            #1 clk = 1;
            #1 clk = 0;
            if (r !== expected) $fatal(1, "r=%d expected %d", r, expected);
        end
    endtask

    initial begin
        step(0);
        rst_n = 1;
        en = 1;
        step(1);
        step(3);
        en = 0;
        step(3);
        for (n=0; n<65536; n=n+1) begin
            {a,b} = n[15:0];
            #1;
            if (sum !== (a+b)) $fatal(1, "sum at %d", n);
            if (result !== {a[3:0]+4'd1,a[3:0]}) $fatal(1, "snapshot at %d", n);
            if (chosen !== a[b[1:0]]) $fatal(1, "read index at %d", n);
            if (swapped !== {a[3:0],a[7:4]} || pair !== swapped || lanes !== swapped)
                $fatal(1, "partial update at %d", n);
            for (i=0; i<8; i=i+1)
                if (reversed[i] !== a[7-i]) $fatal(1, "bit %d at %d", i, n);
            for (i=0; i<8; i=i+1)
                if (parity[i] !== ^(a & (8'hff >> (7-i)))) $fatal(1, "loop at %d", n);
            if (gated !== (a[0] ? parity : 8'd0)) $fatal(1, "mux at %d", n);
        end
        $display("PASS NativeLocalTB");
        $finish;
    end
endmodule
