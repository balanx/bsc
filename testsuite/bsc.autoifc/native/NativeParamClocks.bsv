package NativeParamClocks;

import NativeParamsLib::*;

interface Domains;
    (* always_ready *) method Bit#(8) which;
endinterface

module (Clock c2, Integer depth, Reset r2) mkBuffer(output #(8) y);
    Reg#(Bit#(8)) r <- mkReg(fromInteger(depth), clocked_by c2, reset_by r2);
    assign y = fromInteger(depth);
endmodule

(* synthesize *)
module mkNativeClockArgs#(Clock c2, Reset r2)(Domains);
    Clock c1 <- exposeCurrentClock;
`ifdef MISSING
    let u <- mkMixed(c2);
`elsif REVERSE
    let u <- mkMixed(r2,c2);
`else
    let u <- mkMixed(c2,r2);
`endif
`ifdef FIELD
    assign u.c2 = c2;
`endif
    let b <- mkBuffer(c2,4,r2);
    Bool domains = clockOf(u.count) == c1;
    method which = domains ? b.y : 0;
endmodule

endpackage
