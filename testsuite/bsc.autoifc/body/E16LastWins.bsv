package E16LastWins;

interface Ifc16;
   (* always_ready, always_enabled, prefix = "" *)
   method Action en((* port = "en" *) Bool v);
   (* always_ready, always_enabled, prefix = "" *)
   method Action b((* port = "b" *) Bit#(8) v);
   (* always_ready *)
   method Bit#(8) o;
endinterface

// "default + override" computed in an ordinary variable at module level,
// with a static override and a runtime (dynamic) override; port driven once.
(* synthesize *)
module mkLastWins(Ifc16);
   Wire#(Bool)    en_w <- mkBypassWire;
   Wire#(Bit#(8)) b_w  <- mkBypassWire;
   Bool    en_v = en_w;
   Bit#(8) b_v  = b_w;

   Integer mode = 1;
   Bit#(8) v = 0;              // default
   if (mode == 1) v = 8'h55;   // static override (elaboration time)
   if (en_v) v = b_v;          // runtime override -> mux
   Bit#(8) o_v = v;            // "o = v;" drives the port once

   return (interface Ifc16;
              method Action en(Bool x); en_w <= x; endmethod
              method Action b(Bit#(8) x); b_w <= x; endmethod
              method o = o_v;
           endinterface);
endmodule

endpackage
