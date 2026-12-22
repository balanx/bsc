package E21c;

import E0Add :: *;

// combinational adder: internal wires instantiated with "reset_by noReset",
// so the module needs no default reset (RST_N port removed)
(* synthesize, no_default_reset *)
module mkAddNR2(AddIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire(reset_by noReset);
   Wire#(Bit#(8)) b_w <- mkBypassWire(reset_by noReset);
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action b(Bit#(8) v); b_w <= v; endmethod
   method sum = a_w + b_w;
endmodule

endpackage
