module NativePortTypesTB;
    reg clk = 0, rstn = 0;
    always #5 clk = !clk;
    wire [7:0] bits, count, constantOut;
    wire [2:0] hi;
    wire [4:0] lo;
    wire v0, v1;
    mkNativePorts_expanded ports(
        .CLK(clk), .RST_N(rstn),
        .words_0(4'h2), .words_1(4'hb), .bits(bits), .count(count),
        .a_0_d_hi(3'd3), .a_0_d_lo(5'd0), .a_0_valid(v0),
        .a_1_d_hi(3'd5), .a_1_d_lo(5'd9), .a_1_valid(v1),
        .b_d_hi(hi), .b_d_lo(lo), .b_valid(1'b1));
    mkOnlyOutput_expanded single(.CLK(clk), .RST_N(rstn), .result(constantOut));

    // Positional declarations stay in index order. Packed element zero
    // is the low nibble in both the wrapper and the generated include.
    wire [3:0] p0, p1;
    wire [7:0] packedBits;
    mkVectorPins_expanded positional(clk, rstn, 4'h3, 4'hd, 8'h6a, p0, p1, packedBits);
    VectorInclude viaInclude();
    Encodings enc();

    // A legacy split method has several physical arguments and results.
    wire [7:0] x;
    wire [3:0] z;
    wire a;
    wire [15:0] b;
    mkSplitPortTypes_expanded split(
        .CLK(clk), .RST_N(rstn), .transform_1_x(8'd6),
        .transform_1_y_a(1'b1), .transform_1_y_b(16'h5a3c), .transform_1_z(4'h9),
        .transform_x(x), .transform_y_a(a), .transform_y_b(b), .transform_z(z));

    initial begin
        @(negedge clk);
        rstn = 1;
        if ({bits,hi,lo,v0,v1,constantOut} !== {8'hb2,3'd5,5'd9,2'b11,8'ha5})
            $fatal(1, "native payload or vector order");
        if ({p0,p1,packedBits} !== {4'ha,4'h6,8'hd3})
            $fatal(1, "positional order or packed bit order");
        if ({x,a,b,z} !== {8'd7,1'b1,16'h5a3c,4'h9}) $fatal(1, "split method");
        if (count !== 8'd0) $fatal(1, "reset");
        wait (enc.done);
        $display("PASS NativePortTypesTB");
        $finish;
    end
endmodule

module VectorInclude;
    `include "mkVectorPins.include.v"
    assign CLK = 0;
    assign RST_N = 1;
    assign lanes_0 = 4'h8;
    assign lanes_1 = 4'hc;
    assign wordIn = 8'h52;
    initial begin
        #1;
        if ({parts_0,parts_1,wordOut} !== {4'h2,4'h5,8'hc8})
            $fatal(1, "include packed bit order");
    end
endmodule

module Encodings;
    `include "mkEncoding.include.v"
    reg [7:0] x;
    reg done = 0;
    integer i;
    wire [7:0] packedIn = {x[3:0], x[7:4]};
    wire [7:0] packedOut, observed, payload;
    assign CLK = 0;
    assign RST_N = 1;
    assign f_custom = packedIn;
    assign f_standard_hi = x[7:5];
    assign f_standard_lo = x[4:0];
    assign wordIn = x;
    mkEncoding_expanded wrapped(
        .CLK(CLK), .RST_N(RST_N), .wordIn(x), .seen(observed),
        .f_custom(packedIn), .f_standard_hi(x[7:5]), .f_standard_lo(x[4:0]),
        .g_custom(packedOut), .g_standard_hi(payload[7:5]), .g_standard_lo(payload[4:0]));
    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            x = i;
            #1;
            if ({observed, packedOut, payload} !== {x, packedIn, x} ||
                {seen, g_custom, g_standard_hi, g_standard_lo} !== {x, packedIn, x})
                $fatal(1, "custom Bits in wrapper or include, x = %h", x);
        end
        done = 1;
    end
endmodule
