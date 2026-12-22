package E9bUndriven;

import E0Add :: *;

interface OutIfc9b;
   (* always_ready *)
   method Bit#(8) o;
endinterface

// u1.b (always_enabled input) is never driven
(* synthesize *)
module mkUndrivenB(OutIfc9b);
   AddIfc u1 <- mkAdd;
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_a; u1.a(5); endrule
   method o = u1.sum;
endmodule

endpackage
