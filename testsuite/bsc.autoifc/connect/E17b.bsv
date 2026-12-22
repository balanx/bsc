package E17b;

import E0Add :: *;

interface OIfc17b;
   (* always_ready *) method Bit#(8) o;
endinterface

// same adder but NOT synthesized: it is inlined into the parent
module mkAddInl(AddIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire;
   Wire#(Bit#(8)) b_w <- mkBypassWire;
   Bit#(8) sum_v = a_w + b_w;
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action b(Bit#(8) v); b_w <= v; endmethod
   method sum = sum_v;
endmodule

// loop through an inlined instance: u.sum -> u.a
(* synthesize *)
module mkLoopInl(OIfc17b);
   AddIfc u <- mkAddInl;
   (* fire_when_enabled, no_implicit_conditions *) rule c1; u.a(u.sum + 1); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c2; u.b(2); endrule
   method o = u.sum;
endmodule

endpackage
