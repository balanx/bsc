package E21b;

import E0Add :: *;

// purely combinational adder without clock and reset ports
(* synthesize, no_default_clock, no_default_reset *)
module mkAddNC(AddIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire;
   Wire#(Bit#(8)) b_w <- mkBypassWire;
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action b(Bit#(8) v); b_w <= v; endmethod
   method sum = a_w + b_w;
endmodule

endpackage
