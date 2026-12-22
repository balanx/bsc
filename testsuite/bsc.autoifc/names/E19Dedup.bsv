package E19Dedup;

import Vector :: *;

interface Ifc19;
   (* always_ready *) method Bit#(8) o;
endinterface

// the same instance variable name created three times in a loop
(* synthesize *)
module mkDedup(Ifc19);
   Vector#(3, Reg#(Bit#(8))) rs = newVector;
   for (Integer i = 0; i < 3; i = i + 1) begin
      Reg#(Bit#(8)) r <- mkReg(fromInteger(i));
      rs[i] = r;
   end
   rule tick; for (Integer i = 0; i < 3; i = i + 1) rs[i] <= rs[i] + 1; endrule
   return (interface Ifc19; method o = rs[0] + rs[1] + rs[2]; endinterface);
endmodule

endpackage
