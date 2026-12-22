module NativeWireTB;
    reg [7:0] x;
    reg sel;
    wire [7:0] y, back, selected, a, b;
    wire low;
    reg [7:0] expected;
    integer i;

    mkWireParent dut(.CLK(1'b0), .RST_N(1'b1), .x(x), .sel(sel),
                     .y(y), .back(back), .selected(selected), .low(low));
    mkWireLegacy old_parent(.CLK(1'b0), .RST_N(1'b1), .a(a), .b(b));

    initial begin
        for (i=0; i<512; i=i+1) begin
            {sel,x} = i[8:0];
            expected = {x[3:0]+4'd1,x[3:0]};
            #1;
            if (back !== expected || low !== x[x[5:4]]) $fatal(1,"readback at %d",i);
            if (y !== expected+x) $fatal(1,"sum at %d",i);
            if (selected !== (sel ? expected+8'd10 : y+8'd4)) $fatal(1,"select at %d",i);
            if (a !== 3 || b !== 8) $fatal(1,"legacy parent at %d",i);
        end
        $display("PASS NativeWireTB");
    end
endmodule
