package E25D;

import E25Lib :: *;

// the value actual of E25A::mkSpecA (k = 3) written as an expression that is
// evaluated inside mkWork: only the numbering of temporary names shifts
(* synthesize *)
module mkSpecD(WorkIfc#(Bit#(8), 4));
   let m <- mkWork(1 + 2);
   return m;
endmodule

endpackage
