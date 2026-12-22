module NativeClosureTB;
    reg [7:0] x;
    wire y;
    mkClosureReads dut(.CLK(1'b0), .RST_N(1'b1), .x(x), .y(y));
    initial begin
        for (integer i = 0; i < 256; i = i + 1) begin
            x = i;
            #1;
            if (y !== x[0]) $fatal(1, "x=%h y=%b", x, y);
        end
        $display("PASS NativeClosureTB");
        $finish;
    end
endmodule
