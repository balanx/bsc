package E25B;

import E25Lib :: *;

typedef Bit#(8) Byte;

// branch B: different elaboration first
(* synthesize *)
module mkBranchB(WorkIfc#(UInt#(12), 5));
   WorkIfc#(UInt#(12), 5) w <- mkWork(11);
   method o = w.o;
   method Action put(UInt#(12) x) = w.put(x);
endmodule

// the same specialization as E25A::mkSpecA, with the type actuals written
// differently: Byte for Bit#(8), TAdd#(2,2) for 4
(* synthesize *)
module mkSpecB(WorkIfc#(Byte, TAdd#(2,2)));
   let m <- mkWork(3);
   return m;
endmodule

endpackage
