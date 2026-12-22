package E21d;

import E0Add :: *;

// combinational adder: internal wires with no clock and no reset,
// module without default clock and reset (CLK and RST_N removed)
(* synthesize, no_default_clock, no_default_reset *)
module mkAddNC2(AddIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire(clocked_by noClock, reset_by noReset);
   Wire#(Bit#(8)) b_w <- mkBypassWire(clocked_by noClock, reset_by noReset);
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action b(Bit#(8) v); b_w <= v; endmethod
   method sum = a_w + b_w;
endmodule

endpackage
