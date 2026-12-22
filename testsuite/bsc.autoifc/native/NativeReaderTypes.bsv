package NativeReaderTypes;

import NativeReaderLib::*;
import Vector::*;

interface ReaderMethod;
    method Bit#(8) plus(Bit#(8) delta);
    method Action put(Bit#(8) delta);
endinterface

(* synthesize *)
module mkReaderMethod(ReaderMethod);
    let u <- mkReaderLeaf;
    Reg#(Bit#(8)) r <- mkReg(0);
    assign u.a = 9;
    method Bit#(8) plus(Bit#(8) delta) = readWide(u) + delta + r;
    method Action put(Bit#(8) delta);
        r <= readWide(u) + delta;
    endmethod
endmodule

// The inferred width belongs to this function, including its loop body.
function Bit#(16) sumReads(MkReaderLeafIfc p);
    Bit#(16) acc = 0;
    for (Integer i = 0; i < 3; i = i+1) begin
        let v = readWide(p);
        acc = acc + v;
    end
    return acc;
endfunction

// The index depends on a type variable in the closure, not in the module.
// Calling either closure checks only the bits selected by that call.
module mkReaderCapture(input #(8) x output #(8) y output #(16) total);
    let u <- mkReaderLeaf;
    function Bit#(1) byWidth(Bit#(n) arg) = u.a[valueOf(n)-1];
    function Bit#(1) byIndex(Integer i) = u.a[i];
    let readAt = byIndex;
    assign u.a[0] = x[0];
`ifdef CAPTURE_WIDTH
    let unused = byWidth(2'b00);
`elsif CAPTURE_ALIAS
    let unused = readAt(2);
`elsif CAPTURE_VALUE
    function Bit#(1) now = u.a[3];
`elsif CAPTURE_LOOP
    let unused = sumReads(u);
`endif
    let lo = byWidth(1'b0) & readAt(0);
    assign u.a[7:1] = x[7:1];
    assign y = {byWidth(8'b0), u.a[6:1], lo};
    assign total = sumReads(u);
endmodule

// readWide has a result-only width. The read check must use the same
// instantiation as the expression, even if a later use fixes that width.
module mkReaderTypes(input #(8) x output #(8) y output reg #(16) prev = 0);
    let u <- mkReaderLeaf;
    function Bit#(8) nested(MkReaderLeafIfc p);
        function Bit#(n) via(MkReaderLeafIfc q) provisos(Add#(8,k,n)) = readWide(q);
        return via(p) + 1;
    endfunction

`ifdef INFERRED
    let v = readWide(u);
    Bit#(16) w = v;
    assign y = truncate(w);
    assign u.a = x;
`elsif INLINE
    assign y = x[0] == 0 ? readWide(u) : x;
    assign u.a = x;
`elsif NESTED
    assign y = nested(u);
    assign u.a = x;
`elsif CALLBACK
    let v = Vector::map(readPrefix(u), Vector::genVector);
    Vector#(2,Bit#(8)) ws = v;
    assign y = ws[1];
    assign u.a = x;
`elsif RULE_LOCAL
    rule early;
        function Bit#(8) localRead(MkReaderLeafIfc q) = q.a;
        let unused = localRead(u);
        prev <= 0;
    endrule
    assign y = x;
    assign u.a = x;
`elsif ACTION
    function Action save(MkReaderLeafIfc p);
        action
            prev <= readWide(p);
        endaction
    endfunction
    rule early;
        save(u);
    endrule
    assign y = x;
    assign u.a = x;
`elsif CAPTURE
    function Bit#(n) offset(Bit#(n) d) provisos(Add#(8,k,n)) = readWide(u) + d;
    Bit#(16) unused = offset(1);
    assign y = x;
    assign u.a = x;
`elsif RULE
    rule early;
        prev <= readWide(u);
    endrule
    assign y = x;
    assign u.a = x;
`else
    Bit#(8) skipped = False ? readWide(u) : x;
    assign u.a = x;

    // Two calls to the same function in one expression have independent widths.
    match {.lo, .hi} = tuple2(readWide(u), readWide(u));
    Bit#(8) a = lo;
    Bit#(16) b = hi;
    let v = Vector::map(readPrefix(u), Vector::genVector);
    Vector#(2,Bit#(8)) ws = v;
    function Bit#(n) offset(Bit#(n) d) provisos(Add#(8,k,n)) = readWide(u) + d;
    Bit#(8) first = offset(0);
    Bit#(16) second = offset(1);
    let delayed = readWide(u);
    Bit#(16) w = delayed;
    rule update;
        let value = readWide(u);
        prev <= value;
    endrule
    Bit#(8) out = skipped;
    if (readWide(u) == x) out = nested(u);
    assign y = out;
`endif
endmodule

endpackage
