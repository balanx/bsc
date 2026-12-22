package E9Undriven;

import E0Add :: *;

interface OutIfc9;
   (* always_ready *)
   method Bit#(8) o;
endinterface

// u1.b (always_enabled input) is never driven; u1.a is driven twice
(* synthesize *)
module mkUndriven(OutIfc9);
   AddIfc u1 <- mkAdd;
   Bit#(8) u1_a = 5;
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_a; u1.a(u1_a); endrule
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_a2; u1.a(7); endrule
   method o = u1.sum;
endmodule

endpackage
