package E3bClash;

interface CIfc;
   (* always_ready *)
   method Bit#(8) r;
   (* always_ready *)
   method Bit#(8) sum;
   (* always_ready, always_enabled, prefix = "" *)
   method Action a((* port = "a" *) Bit#(8) v);
endinterface

// Reg instance named like output port "r"; bypass wire instance named like input port "a"
(* synthesize *)
module mkClashB(CIfc);
   Reg#(Bit#(8)) r <- mkReg(0);
   Wire#(Bit#(8)) a <- mkBypassWire;
   Bit#(8) sum = r + a;
   rule tick; r <= r + a; endrule
   return (interface CIfc;
              method r = r;
              method sum = sum;
              method Action a(Bit#(8) v); a <= v; endmethod
           endinterface);
endmodule

endpackage
