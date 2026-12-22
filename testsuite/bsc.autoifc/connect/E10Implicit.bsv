package E10Implicit;

import FIFO :: *;
import E0Add :: *;

interface OIfc10;
   (* always_ready *)
   method Bit#(8) o;
endinterface

// own output and instance input both driven by an expression with an implicit condition
(* synthesize *)
module mkImplicit(OIfc10);
   FIFO#(Bit#(8)) f <- mkFIFO;
   AddIfc u1 <- mkAdd;
   (* fire_when_enabled, no_implicit_conditions *)
`ifdef INPUT_IMPLICIT
   rule drive_a; u1.a(f.first); endrule      // instance input with an implicit condition: G0005
`else
   rule drive_a; u1.a(0); endrule
`endif
   (* fire_when_enabled, no_implicit_conditions *)
   rule drive_b; u1.b(1); endrule
`ifdef INPUT_IMPLICIT
   method o = u1.sum;
`else
   method o = f.first + u1.sum;              // own output with an implicit condition: G0006
`endif
endmodule

endpackage
