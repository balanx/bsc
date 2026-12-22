module NativeParamsTB;
    reg [7:0] x;
    wire [7:0] y, copy, z, n, bits, sel, sum;
    integer i;

    mkNativeParams dut(.CLK(1'b0), .RST_N(1'b1), .x(x), .y(y), .copy(copy),
                       .z(z), .n(n), .bits(bits), .sel(sel), .sum(sum));

    initial begin
        for (i=0; i<256; i=i+1) begin
            x = i[7:0];
            #1;
            if (y !== x+x+8'd11 || copy !== x) $fatal(1, "inference at %d",i);
            if (z !== x+8'd8 || n !== 8'd5) $fatal(1, "arguments at %d",i);
            if (bits !== {2{x[3:0]}}+8'd1) $fatal(1, "partial at %d",i);
            if (sel !== (x[0] ? x+8'd1 : {2{x[3:0]}})) $fatal(1, "index at %d",i);
            if (sum !== x+x+x+8'd6) $fatal(1, "loop at %d",i);
        end
        $display("PASS NativeParamsTB");
    end
endmodule
