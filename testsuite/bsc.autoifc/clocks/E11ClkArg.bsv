package E11ClkArg;

interface CIfc11;
   (* always_ready *)
   method Bit#(8) q;
endinterface

// Clock/Reset as module arguments of a synthesized module
(* synthesize *)
module mkClkArg#(Clock c2, Reset r2)(CIfc11);
   Reg#(Bit#(8)) r <- mkReg(0, clocked_by c2, reset_by r2);
   rule tick; r <= r + 1; endrule
   method q = r;
endmodule

endpackage
