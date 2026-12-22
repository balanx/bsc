package E0Add;

interface AddIfc;
   (* always_ready, always_enabled, prefix = "" *)
   method Action a((* port = "a" *) Bit#(8) v);
   (* always_ready, always_enabled, prefix = "" *)
   method Action b((* port = "b" *) Bit#(8) v);
   (* always_ready *)
   method Bit#(8) sum;
endinterface

(* synthesize *)
module mkAdd(AddIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire;
   Wire#(Bit#(8)) b_w <- mkBypassWire;
   Bit#(8) sum_v = a_w + b_w;
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action b(Bit#(8) v); b_w <= v; endmethod
   method sum = sum_v;
endmodule

endpackage
