package E15Dup;

import Vector :: *;

interface Ifc15;
   (* always_ready *) method Vector#(2, Bit#(8)) co_x;
endinterface

// Output port elements tracked with Maybe at elaboration time:
//   Invalid      = not assigned yet
//   Valid e      = assigned
// This baseline models "co[k].x = e" by checking isValid before storing Valid e.
// The loop below assigns element 1 twice (i = 1 and i = 2).
(* synthesize *)
module mkDup(Ifc15);
   Vector#(2, Maybe#(Bit#(8))) co_out = replicate(tagged Invalid);
   for (Integer i = 0; i < `DUPN; i = i + 1) begin
      Integer k = min(i, 1);
      if (isValid(co_out[k])) begin
         Empty dup <- error("duplicate assignment to co[" + integerToString(k) + "].x");
      end
      co_out[k] = tagged Valid fromInteger(i);
   end
   function Bit#(8) fin(Integer k, Maybe#(Bit#(8)) m) =
      fromMaybe(warning("output co[" + integerToString(k) + "].x is not assigned, tied to 0", 0), m);
   return (interface Ifc15;
              method co_x = zipWith(fin, genVector, co_out);
           endinterface);
endmodule

endpackage
