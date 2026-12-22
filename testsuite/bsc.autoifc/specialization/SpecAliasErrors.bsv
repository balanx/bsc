package SpecAliasErrors;

module #(numeric w) (Integer k) mkWide (input #(w) a output #(w) y);
    assign y = a + fromInteger(k);
endmodule

module mkPlain (input #(8) a output #(8) y);
    assign y = a;
endmodule

module (Clock c2) mkClockOnly (input #(8) a output #(8) y);
    assign y = a;
endmodule

module (Clock c2, Integer k) mkClockMixed (input #(8) a output #(8) y);
    assign y = a + fromInteger(k);
endmodule

module mkOld(Empty);
endmodule

`ifdef NOT_NATIVE
module mkBad = mkOld;
`endif
`ifdef MISSING_TYPES
module mkBad = mkWide(3);
`endif
`ifdef NO_PARAMS
module mkBad = mkPlain;
`endif
`ifdef CLOCK_ONLY
module mkBad = mkClockOnly(noClock);
`endif
`ifdef CLOCK_MIXED
module mkBad = mkClockMixed(noClock, 3);
`endif
`ifdef NESTED
module mkHolder(Empty);
    module mkBad = mkWide#(8)(1);
endmodule
`endif
`ifdef SHAPE
module mkBad = mkWide.y;
`endif
`ifdef ATTRIBUTES
(* synthesize *)
module mkBad = mkWide#(8)(1);
`endif
`ifdef DYNAMIC
module mkBad = mkWide#(8)(?);
`endif

endpackage
