package E25C;

import E25Lib :: *;

// control: the same module with a different value actual (k = 4)
(* synthesize *)
module mkSpecC(WorkIfc#(Bit#(8), 4));
   let m <- mkWork(4);
   return m;
endmodule

endpackage
