package E7Uninit;

interface OIfc;
   (* always_ready *)
   method Bit#(8) o;
endinterface

// output declared but never assigned
(* synthesize *)
module mkUninit(OIfc);
   Bit#(8) o_v;
   method o = o_v;
endmodule

endpackage
