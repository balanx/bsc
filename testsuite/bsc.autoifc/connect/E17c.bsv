package E17c;

import E0Add :: *;

interface OIfc17c;
   (* always_ready *) method Bit#(8) o;
endinterface

// a hand-written import "BVI" of a Verilog adder; the combinational path
// A -> SUM is declared only when WITHPATH is defined
import "BVI" add_v =
module mkAddBVI(AddIfc);
   default_clock clk(CLK);
   default_reset rst(RST_N);
   method a(A) enable((*inhigh*) EN_A);
   method b(B) enable((*inhigh*) EN_B);
   method SUM sum();
   schedule (a, b, sum) CF (a, b, sum);
`ifdef WITHPATH
   path (A, SUM);
`endif
`ifdef WITH_B_PATH
   path (B, SUM);
`endif
endmodule

`ifdef NATIVE_BRIDGE
// The native wrapper can only propagate paths declared by the BVI.
module mkBridge(input #(8) a, b output #(8) y);
   AddIfc u <- mkAddBVI;
   (* fire_when_enabled, no_implicit_conditions *) rule drive;
      u.a(a);
      u.b(b);
   endrule
   assign y = u.sum;
endmodule

module mkParent(input #(8) x output #(8) y);
   let u <- mkBridge;
`ifdef FEEDBACK_A
   assign u.a = u.y + 1;
   assign u.b = x;
`elsif FEEDBACK_B
   assign u.a = x;
   assign u.b = u.y + 1;
`else
   assign u.a = x;
   assign u.b = 2;
`endif
   assign y = u.y;
endmodule
`else
// loop through the BVI instance: u.sum -> u.a
(* synthesize *)
module mkLoopBVI(OIfc17c);
   AddIfc u <- mkAddBVI;
   (* fire_when_enabled, no_implicit_conditions *) rule c1; u.a(u.sum + 1); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c2; u.b(2); endrule
   method o = u.sum;
endmodule
`endif

endpackage
