package E2Loop;

import E0Add::*;

interface OutIfc;
   (* always_ready *)
   method Bit#(8) o;
endinterface

// u1.a is driven from u1.sum: combinational loop through the instance
(* synthesize *)
module mkLoop(OutIfc);
   AddIfc u1 <- mkAdd;
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_a; u1.a(u1.sum + 1); endrule
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_b; u1.b(3); endrule
   method o = u1.sum;
endmodule

endpackage
