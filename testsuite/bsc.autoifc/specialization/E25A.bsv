package E25A;

import E25Lib :: *;

// branch A: other elaboration first (mkWork with other actuals, inlined)
(* synthesize *)
module mkBranchA(WorkIfc#(Bit#(16), 3));
   WorkIfc#(Bit#(16), 3) w1 <- mkWork(7);
   WorkIfc#(Bit#(16), 3) w2 <- mkWork(9);
   method o = w1.o + w2.o;
   method Action put(Bit#(16) x);
      w1.put(x);
      w2.put(x + 1);
   endmethod
endmodule

// stand-in for the specialization mkWork#(Bit#(8), 4)(3), elaborated on its own
(* synthesize *)
module mkSpecA(WorkIfc#(Bit#(8), 4));
   let m <- mkWork(3);
   return m;
endmodule

endpackage
