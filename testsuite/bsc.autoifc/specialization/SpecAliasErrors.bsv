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
`ifdef UNBOUND_CLOCK
module mkBad = mkClockOnly(c2);
`endif
`ifdef WRONG_CLOCK
module mkBad = mkClockMixed(noReset, 3);
`endif
`ifdef MISSING_VALUE
module mkBad = mkClockMixed(noClock);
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
