package ParamsValues;

import Vector::*;

// Type arguments are inferred from the types of the value arguments
// (syntax.md 6.1).
module #(numeric n) (Vector#(n, Integer) coeffs) mkFilter(input #(8) x output #(8) y);
    Integer s = 0;
    for (Integer i = 0; i < valueOf(n); i = i + 1) s = s + coeffs[i];
    assign y = x + fromInteger(s);
endmodule

module #(numeric w) (Bit#(w) init) mkInit(output #(w) y);
    assign y = init;
endmodule

module mkValuesTop(input #(8) x output #(8) y, z, output #(4) q);
`ifdef AMBIGUOUS
    // An unsized literal does not give w.
    let h <- mkInit(5);
    assign y = x; assign z = x; assign q = 0;
`elsif MISMATCH
    // The explicit type argument conflicts with the length of cs.
    Vector#(3, Integer) cs = replicate(2);
    let f <- mkFilter#(4)(cs);
    assign f.x = x;
    assign y = f.y; assign z = x; assign q = 0;
`else
    Vector#(3, Integer) cs = replicate(2);
    let f <- mkFilter(cs);                      // n = 3, the length of cs
    let g <- mkFilter(cons(1, cons(2, nil)));   // n = 2
    let h <- mkInit(4'd5);                      // w = 4, the width of 4'd5
    assign f.x = x; assign g.x = x;
    assign y = f.y; assign z = g.y; assign q = h.y;
`endif
endmodule

endpackage
