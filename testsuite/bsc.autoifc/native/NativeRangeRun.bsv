package NativeRangeRun;

import NativeRange::*;
import Vector::*;

module mkRangeRun(Empty);
    Reg#(Bit#(10)) tick <- mkReg(0);
    Reg#(Bit#(16)) previous <- mkReg(0);
    Bit#(1) sel = tick[0];
    Bit#(8) x = tick[8:1] ^ (sel == 0 ? 8'h12 : 8'h34);
    let u <- mkRangeDynamic;
    let w <- mkRangeUnion;
    assign u.x = x;
    assign u.sel = sel;
    assign w.x = x;
    assign w.src.x = tagged Wide x;

    rule check;
        Bit#(16) lanes = sel == 0 ? {8'b0,x} : {x,8'b0};
        Bit#(8) mask = {3'b0,x[6],3'b0,x[7]} << x[1:0];
        Bit#(8) odd = 8'h55 | (zeroExtend(x[7]) << {x[2], ~x[1], 1'b1});
        Bit#(2) two = truncate(x >> x[1:0]);
        if (pack(w.y) != {1'b0,x} || w.child != pack(w.y) ||
            w.direct != pack(w.y) || w.grouped != pack(w.y) ||
            pack(w.rec) != {1'b0,x,1'b1} || pack(w.choice) != w.expectedChoice ||
            u.bits != mask || u.masked != odd || u.slice != two || u.selected != x[5] ||
            pack(u.lanes) != lanes || u.readback != lanes ||
            u.children != lanes || u.registers != previous || pack(u.stored) != previous) begin
            $display("FAIL input %h, selector %d", x, sel);
            $finish(1);
        end
        // Observe the result of the final register write one cycle later.
        if (tick == 512) begin
            $display("PASS 512 inputs");
            $finish(0);
        end
        previous <= sel == 0 ? {previous[15:8],x} : {x,previous[7:0]};
        tick <= tick + 1;
    endrule
endmodule

endpackage
