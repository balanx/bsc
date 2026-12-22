module CompositeTB;
    reg [7:0] x, z;
    reg sel, valid, ready;
    wire chain_r, chain_v, generic_r, generic_v;
    wire r0, r1, selected_v;
    wire [7:0] selected_x;
    wire [7:0] chain_x, generic_x, alias_a, alias_b, bits, copy_x, copy_z;
    wire [7:0] xor1, xor2, xor3, selected, back, repeated_x, repeated_z;
    wire [7:0] inline_b, inline_c, answer, rebound;
    wire [3:0] low;
    wire [7:0] guarded;
    wire edge_a, edge_b;
    reg [7:0] expected, triple;
    reg clk, rst_n;
    wire bridge_ready;
    integer i;

    mkChain chain(.CLK(1'b0), .si_ready(chain_r), .si_valid(valid), .si_x(x),
                  .so_ready(ready), .so_valid(chain_v), .so_x(chain_x));
    mkSelectStream mux(.CLK(1'b0), .sel(sel),
                       .ci_0_x(x), .ci_0_valid(valid), .ci_0_ready(r0),
                       .ci_1_x(z), .ci_1_valid(!valid), .ci_1_ready(r1),
                       .so_x(selected_x), .so_valid(selected_v), .so_ready(ready));
    mkGeneric generic_dut(.CLK(1'b0), .si_ready(generic_r), .si_valid(valid),
                          .si_x(x), .so_ready(ready), .so_valid(generic_v),
                          .so_x(generic_x));
    mkAlias aliases(.CLK(1'b0), .src_x(x), .a(alias_a), .b(alias_b));
    mkBits parts(.CLK(1'b0), .src_x(x), .dst_x(bits));
    mkRebind change(.CLK(1'b0), .en(valid), .src_x(x), .y(rebound));
    mkSlots slots(.CLK(1'b0), .ci_0_x(x), .ci_1_x(z), .sel(sel),
                  .co_0_x(copy_x), .co_1_x(copy_z), .x(xor1), .y(selected), .z(back));
    mkMany many(.CLK(1'b0), .src_0_x(x), .src_1_x(z), .y(xor2));
    mkPartial partial_dut(.CLK(1'b0), .a(x), .b(z), .sel(sel), .low(low), .both(xor3));
    mkRepeated repeated(.CLK(1'b0), .a_0_elem_elem_x(x), .a_1_elem_elem_x(z),
                        .b_0_elem_elem_x(repeated_x), .b_1_elem_elem_x(repeated_z));
    mkInline inline_dut(.CLK(1'b0), .RST_N(1'b1), .a(x), .b(inline_b), .c(inline_c));
    mkOldParent old_parent(.CLK(1'b0), .answer(answer));
    mkParent bridge(.CLK(clk), .RST_N(rst_n), .en(ready), .valid(valid),
                    .x(x), .ready(bridge_ready));
    mkGuardedRead reads(.CLK(1'b0), .RST_N(1'b1), .x(x), .y(guarded),
                        .a(edge_a), .b(edge_b));

    initial begin
        clk = 0;
        rst_n = 0;
        for (i=0; i<2048; i=i+1) begin
            {sel,valid,ready,x} = i[10:0];
            z = x * 5 + 37;
            expected = sel ? z : x;
            triple = x * 3;
            #1;
            if (chain_r !== ready || chain_v !== valid || chain_x !== x+8'd2)
                $fatal(1,"three stages at %d",i);
            if (selected_x !== expected+8'd1 || selected_v !== (valid ^ sel) ||
                r0 !== (!sel && ready) || r1 !== (sel && ready))
                $fatal(1,"selected stream or reverse ready at %d",i);
            if (generic_r !== ready || generic_v !== valid || generic_x !== x)
                $fatal(1,"generic pass-through at %d",i);
            if (alias_a !== x || alias_b !== {2{x[7:4]}} || bits !== alias_b || rebound !== x)
                $fatal(1,"alias or partial drive at %d",i);
            if (copy_x !== x || copy_z !== z || repeated_x !== x || repeated_z !== z)
                $fatal(1,"static vector at %d",i);
            if (selected !== expected || back !== expected || low !== expected[3:0])
                $fatal(1,"dynamic read at %d",i);
            if (guarded !== x || edge_a !== x[0] || edge_b !== ~x[0])
                $fatal(1,"guarded read at %d",i);
            if (xor1 !== (x ^ z) || xor2 !== xor1 || xor3 !== xor1)
                $fatal(1,"vector connections at %d",i);
            if (inline_b !== triple+8'd2 || inline_c !== triple+8'd4 || answer !== 8'd42)
                $fatal(1,"interface argument or legacy parent at %d",i);
        end

        // The legacy Put method stops accepting values after 255.
        #1 clk = 1;
        #1 clk = 0; rst_n = 1; valid = 1; ready = 1; x = 0;
        #1 if (bridge_ready !== 1) $fatal(1,"bridge reset");
        x = 255;
        #1 if (bridge_ready !== 0) $fatal(1,"bridge before write");
        clk = 1;
        #1 clk = 0;
        if (bridge_ready !== 1) $fatal(1,"bridge after write");
        x = 9;
        #1 clk = 1;
        #1 if (bridge_ready !== 0) $fatal(1,"legacy guard");
        $display("PASS CompositeTB");
    end
endmodule
