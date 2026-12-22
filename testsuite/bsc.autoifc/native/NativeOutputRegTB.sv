module NativeOutputRegTB;
    reg CLK = 0, RST_N, en;
    reg [7:0] x;
    wire [7:0] q, previous, tap, coded, decoded;
    wire seen;
    wire [2:0] bits, legacy, domain;
    reg c2 = 0, r2 = 0;

    mkOutputReg dut(.*);
    mkOutputDomain isolated(.CLK(CLK), .RST_N(RST_N),
        .CLK_c2(c2), .RST_N_r2(r2), .y(domain));
    mkOutputBitsBB registered(.CLK(CLK), .RST_N(RST_N),
        .X_0(x[0]), .X_1(x[1]), .X_2(x[2]),
        .Q_0(bits[0]), .Q_1(bits[1]), .Q_2(bits[2]));
    mkLegacyBitsBB ordinary(.CLK(CLK), .RST_N(RST_N),
        .X_0(x[0]), .X_1(x[1]), .X_2(x[2]),
        .Y_0(legacy[0]), .Y_1(legacy[1]), .Y_2(legacy[2]));

    task step(input rst_n, input enable, input [7:0] data,
              input [7:0] expected, input [7:0] prior);
        reg [2:0] plus_one;
        reg [7:0] word;
        begin
            RST_N = rst_n;
            en = enable;
            x = data;
            plus_one = x[2:0] + 3'd1;
            #1 CLK = 1;
            #1 CLK = 0;
            if (q !== expected || tap !== q || seen !== rst_n)
                $fatal(1, "q=%h tap=%h seen=%b", q, tap, seen);
            word = rst_n ? expected : 8'd2;
            if (decoded !== word || coded !== {word[7:1], word[0] ^ word[1]})
                $fatal(1, "coding mismatch decoded=%h coded=%h", decoded, coded);
            if (rst_n && previous !== prior)
                $fatal(1, "previous=%h expected %h", previous, prior);
            if (legacy !== plus_one || bits !== (rst_n ? plus_one : 3'd0))
                $fatal(1, "bit ports x=%h legacy=%h registered=%h", x, legacy, bits);
        end
    endtask

    initial begin
        #1 c2 = 1; #1 c2 = 0;
        if (domain !== 0) $fatal(1, "secondary reset");
        r2 = 1;
        step(0, 1, 8'hff, 8'h00, 8'hxx);
        step(1, 1, 8'h12, 8'h12, 8'h00);
        step(1, 0, 8'h34, 8'h12, 8'h00);
        step(1, 1, 8'h34, 8'h34, 8'h12);
        step(0, 0, 8'h00, 8'h00, 8'hxx);
        if (domain !== 0) $fatal(1, "unexpected primary clock");
        #1 c2 = 1; #1 c2 = 0;
        if (domain !== 3) $fatal(1, "secondary write");
        $display("PASS NativeOutputRegTB");
        $finish;
    end
endmodule
