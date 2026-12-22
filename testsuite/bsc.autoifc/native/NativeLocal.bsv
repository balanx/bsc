package NativeLocal;

import Vector::*;

export mkNativeAdd;

// The test driver selects this module with -g.
(* no_default_reset *)
module mkNativeAdd (
    input #(8) a, b
    output Bit#(8) sum
);
    assign sum = a + b;
endmodule

module mkNativeCount (input en output reg #(8) r = 0);
    // The generated register for r must not steal this name.
    reg #(8) r_reg = 1, last;
    rule tick (en);
        last <= r;
        r <= r + r_reg;
        r_reg <= r_reg + 1;
    endrule
endmodule

typedef struct { Bit#(4) hi; Bit#(4) lo; } Pair deriving (Bits);

module mkNativeParts (
    input #(8) a, input #(2) sel,
    output #(8) result, swapped, reversed
    output Pair pair
    output Vector#(2,Bit#(4)) lanes
    output #(1) chosen
);
    if (False) begin
        let unused = result;
    end
    assign result[3:0] = a[3:0];
    assign chosen = result[sel];
    // A snapshot used here must not freeze the final exported value.
    assign result[7:4] = result[3:0] + 1;

    assign swapped[7:4] = a[3:0];
    assign swapped[3:0] = a[7:4];
    for (Integer i = 0; i < 8; i = i+1)
        assign reversed[i] = a[7-i];
    assign pair.hi = a[3:0];
    assign pair.lo = a[7:4];
    assign lanes[0] = pair.lo;
    assign lanes[1] = pair.hi;
endmodule

module mkNativeOrder(input #(8) x output #(8) y, z);
    assign y[0] = x[0];
    for (Integer i = 1; i < 8; i = i+1)
        assign y[i] = y[i-1] ^ x[i];
    let v = 0;
    if (x[0] == 1) v = y;
    assign z = v;
    reg #(1) previous;
    rule capture;
        Bit#(3) j = x[2:0];
        previous <= y[j];
    endrule
endmodule

// reg is also valid in a traditional module.
(* synthesize *)
module mkLegacyReg(Empty);
    reg flag = False;
    rule tick;
        flag <= !flag;
    endrule
endmodule

endpackage
