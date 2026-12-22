package NativeOutputReg;

// pack(unpack(x)) need not simplify to x in the generated logic.
typedef struct { Bit#(7) hi; Bit#(1) lo; } EncodedReg;
instance Bits#(EncodedReg, 8);
    function Bit#(8) pack(EncodedReg v) = {v.hi, v.lo ^ v.hi[0]};
    function EncodedReg unpack(Bit#(8) x) =
        EncodedReg {hi: x[7:1], lo: x[0] ^ x[1]};
endinstance

module mkOutputReg(input en input #(8) x
                   output reg #(8) q = 0, previous output reg seen = False
                   output reg EncodedReg coded = EncodedReg {hi: 1, lo: 0}
                   output #(8) tap, decoded);
    rule put (en);
        q <= x;
        previous <= q;
        seen <= True;
        coded <= EncodedReg {hi: x[7:1], lo: x[0]};
    endrule
    assign tap = q;
    assign decoded = {coded.hi, coded.lo};
endmodule

// This ordinary register owns the preferred internal name for r.
module mkOutputRegName(input en output reg #(8) r = 0 output #(8) plain);
    reg #(8) r_reg = 1;
    rule put (en);
        r <= r + r_reg;
        r_reg <= r_reg + 1;
    endrule
    assign plain = r_reg;
endmodule

(* bit_blast *)
module mkOutputBits(input #(3) x output reg #(3) q = 0);
    rule put;
        q <= x + 1;
    endrule
endmodule

interface LegacyBits;
    (* always_ready *) method Bit#(3) y;
endinterface

(* synthesize, bit_blast *)
module mkLegacyBits#(Bit#(3) x)(LegacyBits);
    method y = x + 1;
endmodule

(* synthesize *)
module mkOutputDomain#(Clock c2, Reset r2)(LegacyBits);
    let u <- mkOutputBits(clocked_by c2, reset_by r2);
    assign u.x = 3'd2;
    method y = u.q;
endmodule

endpackage
