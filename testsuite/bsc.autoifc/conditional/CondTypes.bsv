package CondTypes;

import StreamIO::*;

// One port name with different types under conditions on type parameters.
module #(numeric n) mkTyped (
    if (valueOf(n) > 4) input #(32) d
    else                input d
    output #(8) y
);
    if (valueOf(n) > 4) assign y = truncate(d);
    else                assign y = d ? 1 : 0;
endmodule

module #(numeric n) mkTypedOut (
    input #(8) a
    if (valueOf(n) == 1) begin
        output #(16) q
        output reg #(4) r = 3
    end else begin
        output Bool q
        output reg #(8) r = 5
    end
);
    if (valueOf(n) == 1) begin
        assign q = zeroExtend(a);
        rule tick; r <= truncate(a); endrule
    end else begin
        assign q = a == 0;
        rule tick; r <= a; endrule
    end
endmodule

module #(numeric n) mkTypedGroup (
    if (valueOf(n) > 4) interface StreamIn#(Bit#(16)) si
    else                interface StreamIn#(Bit#(8)) si
    output #(16) x
);
    if (valueOf(n) > 4) begin
        assign si.ready = True;
        assign x = si.x;
    end else begin
        assign si.ready = False;
        assign x = zeroExtend(si.x);
    end
endmodule

// An 'if' inside a rule selects the declaration as well.
module #(numeric n) mkTypedRule (
    if (valueOf(n) > 4) input #(32) d
    else                input d
    output reg #(8) y = 0
);
    rule tick;
        if (valueOf(n) > 4) y <= truncate(d);
        else y <= d ? 1 : 0;
    endrule
endmodule

// A generic parent uses the port only generically. Its provisos come
// from the child (syntax.md 4.2).
module #(numeric m) mkTypedGeneric (output #(8) y);
    let u <- mkTyped#(m);
    assign u.d = ?;
    assign y = u.y;
endmodule

module mkTypesTop (input #(32) x input b
                   output #(8) y1, y2, y3
                   output #(16) q1 output q2 output #(4) r1 output #(8) r2
                   output #(16) x1, x2
                   output #(8) z1, z2);
    let p <- mkTyped#(8);
    let q <- mkTyped#(2);
    let o1 <- mkTypedOut#(1);
    let o2 <- mkTypedOut#(0);
    let g1 <- mkTypedGroup#(8);
    let g2 <- mkTypedGroup#(2);
    let w <- mkTypedGeneric#(2);
    let k1 <- mkTypedRule#(8);
    let k2 <- mkTypedRule#(2);
    assign k1.d = x;
    assign k2.d = b;
    assign z1 = k1.y;
    assign z2 = k2.y;
    assign p.d = x;
    assign q.d = b;
    assign o1.a = truncate(x);
    assign o2.a = truncate(x);
    assign g1.si.valid = True;
    assign g1.si.x = truncate(x);
    assign g2.si.valid = True;
    assign g2.si.x = truncate(x);
    assign y1 = p.y;
    assign y2 = q.y;
    assign y3 = w.y;
    assign q1 = o1.q;
    assign q2 = o2.q;
    assign r1 = o1.r;
    assign r2 = o2.r;
    assign x1 = g1.x;
    assign x2 = g2.x;
endmodule

// Every pair of different types is separated by an if/else.
module #(numeric n) mkWidths (
    if (valueOf(n) == 0)      input #(8) d
    else if (valueOf(n) == 1) input #(16) d
    else                      input #(32) d
    output #(32) y
);
    if (valueOf(n) == 0)      assign y = zeroExtend(d);
    else if (valueOf(n) == 1) assign y = zeroExtend(d);
    else                      assign y = d;
endmodule

// Same-type declarations in independent branches still merge.
module mkWidthsTop (
    output #(32) y0, y1, y2
    if (True) input #(32) x
    if (True) input #(32) x
);
    let a <- mkWidths#(0);
    let b <- mkWidths#(1);
    let c <- mkWidths#(2);
    assign a.d = truncate(x);
    assign b.d = truncate(x);
    assign c.d = x;
    assign y0 = a.y;
    assign y1 = b.y;
    assign y2 = c.y;
endmodule

endpackage
