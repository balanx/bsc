package CompositeWarnings;

import PortProtocol::*;

interface Pair;
    output #(8) a, b;
endinterface

// These fields have distinct source paths and Verilog names.
interface Nest;
    output #(8) p$x;
    interface ByteOut p;
    interface Pair pair;
endinterface

(* no_default_reset *)
module mkWarn(input #(4) x interface Nest n);
    assign n.p$x = zeroExtend(x);
    assign n.pair.a = ?;
    assign n.pair.b[3:0] = x;
endmodule

(* no_default_reset *)
module mkPair(interface ByteIn d interface ByteOut a,b);
    assign a.x = d.x;
    assign b.x = d.x + 1;
endmodule

(* no_default_reset *)
module mkUse(interface ByteIn src output #(8) y);
    let u <- mkPair;
    assign u.d = src;
    let p = u.a;
    assign y = p.x;
endmodule

endpackage
