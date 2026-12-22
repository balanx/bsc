package ParamsInfer;

import Vector::*;

// A generic child requires Bits of its port type.
module #(type t) mkCarry (input t d output #(8) y);
    assign y = 0;
endmodule

// The parents state no provisos: the compiler adds what the children need.
module #(type u) mkPass (output #(8) y);
    let c <- mkCarry#(u);
    assign c.d = ?;
    assign y = c.y;
endmodule

module #(numeric k) mkTwoLevels (output #(8) y);
    let p <- mkPass#(Bit#(k));
    let q <- mkPass#(Vector#(k, Bool));
    assign y = p.y + q.y;
endmodule

module mkInferTop (output #(8) y1, y2);
    let a <- mkPass#(Bool);
    let b <- mkTwoLevels#(3);
    assign y1 = a.y;
    assign y2 = b.y;
endmodule

`ifdef BAD_INSTANCE
// The proviso is checked where the type is known.
module mkBadTop (output #(8) y);
    let b <- mkPass#(Integer);
    assign y = b.y;
endmodule
`endif
`ifdef LEGACY_PARENT
// A legacy module still states its provisos.
interface OutT#(type t);
    method Bit#(8) y;
endinterface
module mkLegacyPass(OutT#(t));
    let c <- mkCarry#(t);
    assign c.d = ?;
    method y = c.y;
endmodule
`endif

endpackage
