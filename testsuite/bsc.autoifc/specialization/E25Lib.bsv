package E25Lib;

import Vector :: *;

interface WorkIfc#(type t, numeric type n);
   method t o;
   method Action put(t x);
endinterface

function t mix(t x, t y) provisos (Bits#(t, sz), Arith#(t), Bitwise#(t), Ord#(t));
   let a = x + y;
   let b = a ^ (x << 1);
   return (b > y) ? b - y : b + x;
endfunction

// the parameterized module: type parameter t, numeric parameter n, value parameter k
module mkWork#(Integer k)(WorkIfc#(t, n))
   provisos (Bits#(t, sz), Arith#(t), Bitwise#(t), Ord#(t), Literal#(t));
   Vector#(n, Reg#(t)) regs <- replicateM(mkReg(fromInteger(k)));
   rule shift;
      for (Integer i = 1; i < valueOf(n); i = i + 1) begin
         let v = mix(regs[i - 1], fromInteger(k * i));
         regs[i] <= v;
      end
   endrule
   method o = mix(regs[valueOf(n) - 1], regs[0]);
   method Action put(t x);
      let y = mix(x, fromInteger(k));
      regs[0] <= y;
   endmethod
endmodule

endpackage
