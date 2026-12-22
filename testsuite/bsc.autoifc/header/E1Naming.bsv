package E1Naming;

import Vector :: *;

// What a pure-port "StreamIn" would lower to
interface SIn;
   (* always_ready *)
   method Bool ready;
   (* always_ready, always_enabled, prefix = "" *)
   method Action valid((* port = "valid" *) Bool v);
   (* always_ready, always_enabled, prefix = "" *)
   method Action x((* port = "x" *) Bit#(8) v);
endinterface

interface Top;
   interface SIn si;
   interface SIn up;
   interface Vector#(2, SIn) ci;
   (* always_ready *)
   method Bit#(8) r;
endinterface

(* synthesize *)
module mkE1(Top);
   Vector#(4, Wire#(Bool)) vw <- replicateM(mkBypassWire);
   Vector#(4, Wire#(Bit#(8))) xw <- replicateM(mkBypassWire);

   function SIn mkS(Integer i) =
      (interface SIn;
          method Bool ready = vw[i];
          method Action valid(Bool v); vw[i] <= v; endmethod
          method Action x(Bit#(8) v); xw[i] <= v; endmethod
       endinterface);

   Reg#(Bit#(8)) rr <- mkReg(0);
   rule tick; rr <= xw[0] + xw[1] + xw[2] + xw[3]; endrule

   interface si = mkS(0);
   interface up = mkS(1);
   interface ci = map(mkS, cons(2, cons(3, nil)));
   method r = rr;
endmodule

endpackage
