module NativeRangeTB;
    reg CLK = 0, RST_N = 0, sel = 0;
    reg [7:0] x = 0;
    wire [8:0] tagged_word, expected, child, direct, grouped, choice, expectedChoice;
    wire [8:0] src_x = {1'b0, x};
    wire [9:0] rec;
    wire [7:0] y, bits, masked;
    wire [1:0] slice;
    wire [3:0] sparse, reads;
    wire selected;
    wire [15:0] lanes, children, readback, stored, registers;
    reg [15:0] current, previous;
    reg [3:0] odd;
    integer i;

    mkRangeUnion packed_dut(.y(tagged_word), .unused(), .*);
    mkRangeDynamic dut(.*);
    mkRangeReads checks(.y(), .*);

    task tick;
        begin #1 CLK = 1; #1 CLK = 0; end
    endtask

    initial begin
        tick;
        RST_N = 1;
        previous = 0;
        for (i = 0; i < 512; i = i+1) begin
            // Exercise every (x,sel) pair, with different data on adjacent
            // cycles. The first two writes must leave the registers at 3412.
            sel = i[0];
            x = i[8:1] ^ (sel ? 8'h34 : 8'h12);
            tick;
            current = sel ? {x,8'b0} : {8'b0,x};
            previous[8*sel+:8] = x;
            odd = {1'b0,x[3],1'b0,x[4]};
            odd[sel ? 3 : 1] = x[5];
            if (tagged_word !== expected || child !== expected ||
                direct !== expected || grouped !== expected ||
                rec !== {expected,1'b1} || expected !== {1'b0,x} || choice !== expectedChoice)
                $fatal(1,"packed payload at %d", i);
            if (y !== x || slice !== x[x[1:0]+:2] ||
                reads !== {{3{x[x[1:0]]}}, x[x[5] ? 1 : 3]})
                $fatal(1,"read range at %d", i);
            if (bits !== ({3'b0,x[6],3'b0,x[7]} << x[1:0]) || sparse !== odd || selected !== x[5])
                $fatal(1,"drive range at %d", i);
            if (masked !== (8'h55 | ({7'b0,x[7]} << {x[2],~x[1],1'b1})))
                $fatal(1,"inverted selector at %d", i);
            if (lanes !== current || readback !== current || children !== current ||
                registers !== previous || stored !== previous)
                $fatal(1,"demux or register hold at %d", i);
        end
        $display("PASS NativeRangeTB");
        $finish;
    end
endmodule
