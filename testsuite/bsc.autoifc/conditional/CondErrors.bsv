package CondErrors;
import StreamIO::*;
// mkFoo, mkBar and mkMerge: the modules of CondPorts, used here with
// arguments for which some of their ports do not exist.
import CondPorts::*;

`ifdef BODY_USE
// The body reads an input that does not exist for these arguments.
module (Bool hasEn) mkBodyUse (input #(8) a if (hasEn) input en output #(8) y);
    assign y = en ? a : 0;
endmodule
`endif

module mkErrTop (input #(8) x input g output #(8) y1, y2
                 interface StreamOut#(Bit#(8)) so);
    let v <- mkFoo(0, False);
    let m0 <- mkMerge(0);
    let m2 <- mkMerge(2);
    assign v.a = x;
    assign m0.d = x;
`ifdef BODY_USE
    // Two instances of one key: the body, and its error, once.
    let e <- mkBodyUse(False);
    let f <- mkBodyUse(False);
    assign e.a = x;
    assign f.a = x;
`endif
`ifdef DRIVE_ABSENT
    assign v.en = g;
`endif
`ifdef READ_ABSENT
    assign y2 = v.busy ? 1 : 0;
`else
    assign y2 = m2.y;
`endif
    let b0 <- mkBar(0);
    let b1 <- mkBar(1);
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
// These declarations are checked even though mkBad is never instantiated.
`ifdef TYPES_OVERLAP
module #(numeric n) mkBad (
    if (valueOf(n) > 1) input #(8) d
    if (valueOf(n) < 9) input #(16) d
    output y
);
    assign y = True;
endmodule
`endif
`ifdef TYPES_SEPARATE
module #(numeric n) mkBad (
    if (valueOf(n) > 4)  input #(8) d
    if (valueOf(n) <= 4) input #(16) d
    output y
);
    assign y = True;
endmodule
`endif
`ifdef TYPES_NESTED
module #(numeric n) mkBad (
    if (valueOf(n) == 0) input #(8) d
    else begin
        if (valueOf(n) > 1) input #(16) d
        if (valueOf(n) < 9) input #(32) d
    end
    output y
);
    assign y = True;
endmodule
`endif
`ifdef TYPES_PARENT
module #(numeric n) mkBad (
    if (valueOf(n) > 1) begin
        input #(8) d
        if (valueOf(n) < 9) input #(16) d
    end
    output y
);
    assign y = True;
endmodule
`endif
`ifdef TYPES_SAME_POS
// The two 'if' tokens have the same source position but are independent.
module #(numeric n) mkBad (
`line(CondErrors.bsv,10,1,0)
    if (valueOf(n) > 1) input #(8) d
`line(CondErrors.bsv,10,1,0)
    if (valueOf(n) > 8) input a else input #(16) d
    output y
);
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
