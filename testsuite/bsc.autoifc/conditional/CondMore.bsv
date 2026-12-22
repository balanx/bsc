package CondMore;

typedef enum { Slow, Fast, Turbo } Mode deriving (Bits, Eq);

// Enumeration comparison selects ports.
module (Mode mode) mkModed (
    input #(8) d
    if (mode == Fast || mode == Turbo)
        output #(8) quick
    if (mode != Slow && mode != Fast)
        output #(8) turbo
    output #(8) q
);
    assign q = d;
    if (mode == Fast || mode == Turbo) assign quick = d + 1;
    if (mode != Slow && mode != Fast) assign turbo = d + 2;
endmodule

// A condition on the width of a type parameter.
module #(type t) mkSized (
    input t d
    if (valueOf(SizeOf#(t)) != 0)
        output t q
    output #(1) nonEmpty
);
    if (valueOf(SizeOf#(t)) != 0) assign q = d;
    assign nonEmpty = (valueOf(SizeOf#(t)) != 0) ? 1 : 0;
endmodule

// noReset is part of the key and removes the reset port.
module (Reset r2) mkRst (
    input #(8) d
    if (r2 != noReset)
        output reg #(8) held = 0
    output #(8) q
);
    assign q = d;
    if (r2 != noReset) begin
        rule load; held <= d; endrule
    end
endmodule

module (Reset r3) mkCondMoreTop (input #(8) x output #(8) y1, y2, y3, y4, y5, y6 output #(1) e1, e2);
    let s <- mkModed(Slow);
    let f <- mkModed(Fast);
    let t <- mkModed(Turbo);
    assign s.d = x; assign f.d = x; assign t.d = x;
    assign y1 = s.q + f.quick;
    assign y2 = t.quick + t.turbo;
    let a <- mkSized#(Bit#(8));
    let b <- mkSized#(Bit#(0));
    assign a.d = x; assign b.d = 0;
    assign y3 = a.q;
    assign e1 = a.nonEmpty; assign e2 = b.nonEmpty;
    let p <- mkRst(r3);
    let q <- mkRst(noReset);
    assign p.d = x; assign q.d = x;
    assign y4 = p.held;
    assign y5 = q.q;
    assign y6 = p.q;
endmodule

endpackage
