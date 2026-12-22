package CondErrors;
import StreamIO::*;

module (Integer lanes, Bool hasEn) mkErrFoo (
    input #(8) a
    if (hasEn)
        input en
    if (lanes != 0) begin
        interface StreamIn#(Bit#(8)) si
        output busy
    end
    output #(8) y
);
`ifdef BODY_USE
    assign y = en ? a : 0;
`else
    Bool go = True;
    if (hasEn) go = en;
    assign y = go ? a : 0;
`endif
    if (lanes != 0) begin
        assign si.ready = True;
        assign busy = si.valid;
    end
endmodule

module (Integer lanes) mkErrBar (
    if (lanes != 0)
        interface StreamOut#(Bit#(8)) so
    output y
);
    if (lanes != 0) begin
        assign so.valid = True;
        assign so.x = 1;
    end
    assign y = True;
endmodule

// Same name and type in two branches: one port.
module (Integer mode) mkErrMerge (
    if (mode == 0)
        input #(8) d
    else if (mode == 1)
        input #(8) d
    output #(8) y
);
    if (mode < 2) assign y = d; else assign y = 0;
endmodule

module mkErrTop (input #(8) x input g output #(8) y1, y2
                 interface StreamOut#(Bit#(8)) so);
    let v <- mkErrFoo(0, False);
    let w <- mkErrFoo(0, False);
    let m0 <- mkErrMerge(0);
    let m2 <- mkErrMerge(2);
    assign v.a = x;
    assign w.a = x;
    assign m0.d = x;
`ifdef DRIVE_ABSENT
    assign v.en = g;
`endif
`ifdef READ_ABSENT
    assign y2 = v.busy ? 1 : 0;
`else
    assign y2 = m2.y;
`endif
    let b0 <- mkErrBar(0);
    let b1 <- mkErrBar(1);
    assign so.valid = False;
    assign so.x = 0;
`ifdef CONNECT_MISMATCH
    v.si <> b1.so;
`else
    assign b1.so.ready = True;
`endif
    // Both ends absent: nothing to connect.
    v.si <> b0.so;
    assign y1 = v.y + m0.y;
endmodule

`ifdef PORT_IN_COND
module (Bool c) mkBad (input a if (a) input b output y);
    assign y = a;
endmodule
`endif
`ifdef DIFF_TYPES
module (Bool c) mkBad (if (c) input #(8) d else input #(4) d output y);
    assign y = True;
endmodule
`endif
`ifdef SAME_BRANCH
module (Bool c) mkBad (if (c) begin input d input d end output y);
    assign y = True;
endmodule
`endif
`ifdef TYPES_VALUE
module (Integer k) mkBad (if (k > 4) input #(32) d else input d output y);
    assign y = True;
endmodule
`endif
`ifdef TYPES_ARITH
module #(numeric n) mkBad (if (valueOf(n) * 2 > 8) input #(32) d else input d output y);
    assign y = True;
endmodule
`endif
`ifdef TYPES_OUTSIDE
module #(numeric n) mkBad (if (valueOf(n) > 4) input #(32) d else input d output y);
    assign y = d == 0;
endmodule
`endif
`ifdef TYPES_TEXT
module #(numeric n) mkBad (if (valueOf(n) > 4) input #(32) d else input d output y);
    if (valueOf(n) >= 5) assign y = d == 0; else assign y = d;
endmodule
`endif
`ifdef TYPES_DIRECTION
module #(numeric n) mkBad (if (valueOf(n) > 4) input #(32) d else output d output y);
    assign y = True;
endmodule
`endif
`ifdef DYNAMIC
module (Reg#(Bool) r) mkDyn (if (r) input d output y);
    assign y = True;
endmodule
module mkBad (output y);
    Reg#(Bool) q <- mkReg(False);
    let u <- mkDyn(q);
    assign y = u.y;
endmodule
`endif
endpackage
