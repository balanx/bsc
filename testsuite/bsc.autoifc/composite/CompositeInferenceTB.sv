module CompositeInferenceTB;
    reg [13:0] bits;
    wire [7:0] x = bits[7:0], z = ~x;
    wire [7:0] out, ay, cy, bx, dx, y, forwarded;
    wire [13:0] words;
    wire ready, valid, empty;
    integer i;

    mkInferChain chain(.CLK(1'b0), .RST_N(1'b1),
                       .si_x(x), .si_valid(bits[8]), .si_ready(ready),
                       .so_x(out), .so_ready(bits[9]), .so_valid(valid));
    mkInferWords vec(.CLK(1'b0), .RST_N(1'b1),
                     .a_0_x(bits[6:0]), .a_1_x(bits[13:7]),
                     .b_0_x(words[6:0]), .b_1_x(words[13:7]));
    mkOwnRoot root(.CLK(1'b0), .RST_N(1'b1), .a_d_x(x), .a_y(ay),
                   .c_d_x(z), .c_y(cy), .b_d_x(bx), .b_y(z),
                   .d_d_x(dx), .d_y(x), .y(y));
    mkForwardRoot wrapper(.CLK(1'b0), .RST_N(1'b1), .a_x(x), .y(forwarded));
    mkEmptyGroups zero(.CLK(1'b0), .RST_N(1'b1), .sel(bits[0]), .y(empty));

    initial begin
        for (i = 0; i < 16384; i = i + 1) begin
            bits = i;
            #1;
            if ({ready,valid,out} !== {bits[9],bits[8],x} || words !== bits ||
                {ay,cy,bx,dx,y,forwarded,empty} !== {z,x,x,z,x,x,1'b1})
                $fatal(1, "Unexpected group connection at input %d", i);
        end
        $display("PASS CompositeInferenceTB");
    end
endmodule
