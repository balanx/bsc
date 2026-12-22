package NativeBasicConnect;

import Vector::*;

// '<>' between basic ports (syntax.md 5.5). With '<>' and with 'assign'
// the design is the same, and so is its RTL, whichever operand is written
// first.
module #(type t) mkRelay (input t a output t y);
    assign y = a;
endmodule

module (Integer n) mkOptional (if (n > 0) input #(8) a output #(8) y);
    y <> a;
endmodule

module mkWire (input #(8) x input #(8) b output #(8) y output #(8) z);
    let u <- mkRelay;
    let v <- mkRelay;
`ifdef ASSIGN
    assign u.a = x;
    assign v.a = u.y;
    assign y = v.y;
    assign z = b;
`elsif SWAPPED
    x <> u.a;
    u.y <> v.a;
    v.y <> y;
    b <> z;
`else
    u.a <> x;        // an input of this module drives an input of an instance
    v.a <> u.y;      // an output of an instance drives an input of another
    y <> v.y;        // an output of an instance drives an output of this module
    z <> b;          // an input of this module drives an output of this module
`endif
`ifdef BOTH_SOURCES
    x <> u.y;
`elsif BOTH_DRIVEN
    u.a <> v.a;
`elsif EXPRESSION
    u.a <> x + 1;
`elsif TWICE
    assign u.a = b;
`endif
endmodule

// One source drives several targets, one connection each.
module mkFan (input #(8) x output #(8) p output #(8) q);
    let u <- mkRelay#(Bit#(8));
    let v <- mkRelay#(Bit#(8));
    let w <- mkRelay#(Bit#(8));
    u.a <> x;        // x drives u.a and v.a
    x <> v.a;
    w.a <> u.y;      // u.y drives w.a and the output p
    p <> u.y;
    q <> w.y;
endmodule

// Static loops and conditions, as for 'assign'.
module mkChain (input #(8) x output #(8) y);
    Vector#(3, MkRelayIfc#(Bit#(8))) us;
    for (Integer i = 0; i < 3; i = i + 1) begin
        us[i] <- mkRelay;
        if (i == 0) us[i].a <> x;
        else us[i].a <> us[i-1].y;
    end
    y <> us[2].y;
endmodule

`ifdef WIDTH
module mkWidth (input #(8) x output #(4) y);
    MkRelayIfc#(Bit#(4)) u <- mkRelay;
    u.a <> x;
    y <> u.y;
endmodule
`elsif OUTPUT_REG
module mkCounter (output reg #(8) cnt);
    let u <- mkRelay;
    u.a <> cnt;
endmodule
`elsif ABSENT
module mkAbsent (output #(8) y);
    let o <- mkOptional(0);
    assign y = o.y;
endmodule
`endif

// A legacy root connects the ports of its instances in the same way.
(* synthesize *)
module mkLegacyRoot (Empty);
    let u <- mkRelay#(Bit#(8));
    let v <- mkRelay#(Bit#(8));
    Reg#(Bit#(8)) n <- mkReg(0);
    assign u.a = n;
    v.a <> u.y;
    rule tick; n <= n + 1; endrule
endmodule

endpackage
