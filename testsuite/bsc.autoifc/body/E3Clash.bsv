package E3Clash;

interface CIfc;
   (* always_ready *)
   method Bit#(8) r;
   (* always_ready *)
   method Bit#(8) sum;
endinterface

// Reg instance named like the output port "r"; local let named like method "sum"
(* synthesize *)
module mkClash(CIfc);
   Reg#(Bit#(8)) r <- mkReg(0);
   Bit#(8) sum = r + 1;
   rule tick; r <= r + 1; endrule
   method r = r;
   method sum = sum;
endmodule

endpackage
