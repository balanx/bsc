package E17a;

import E0Add :: *;

interface OIfc17a;
   (* always_ready *) method Bit#(8) o;
endinterface

// loop through two instances: u1.sum -> u2.a -> u2.sum -> u1.a
(* synthesize *)
module mkLoop2(OIfc17a);
   AddIfc u1 <- mkAdd;
   AddIfc u2 <- mkAdd;
   (* fire_when_enabled, no_implicit_conditions *) rule c1; u2.a(u1.sum); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c2; u1.a(u2.sum); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c3; u1.b(1); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c4; u2.b(2); endrule
   method o = u2.sum;
endmodule

endpackage
