module NativeReaderTB;
    reg CLK = 0, RST_N = 0;
    reg [7:0] x = 0;
    wire [7:0] captured, incremented;
    wire [15:0] prev, total;
    integer i;

    mkReaderCapture closures(.y(captured), .*);
    mkReaderTypes widths(.y(incremented), .*);

    initial begin
        #1 CLK = 1;
        #1 CLK = 0;
        RST_N = 1;
        for (i = 0; i < 256; i = i+1) begin
            x = i;
            #1;
            if (captured !== x || incremented !== x + 8'd1)
                $fatal(1, "captured read or generic width at %d", i);
            if (total !== 16'd3 * x)
                $fatal(1, "generic loop read at %d", i);
            CLK = 1;
            #1 CLK = 0;
            if (prev !== {8'd0,x})
                $fatal(1, "generic register write at %d", i);
        end
        $display("PASS NativeReaderTB");
        $finish;
    end
endmodule
