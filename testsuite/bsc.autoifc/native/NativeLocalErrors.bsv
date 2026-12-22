package NativeLocalErrors;

import FIFO::*;
import Vector::*;
`ifdef IMPORT_COLLISION
import NativeLocal::*;
module mkNativeAdd(input x output y);
    assign y = x;
endmodule
`elsif FLAT_COLLISION
interface Sub;
    output Bool ready;
endinterface
module mkBadPorts(output si_ready interface Sub si);
    assign si_ready = True;
    assign si.ready = False;
endmodule
`elsif INDEX_COLLISION
// The diagnostic recovers the indices of the vector elements.
interface Lane;
    input Bit#(8) x;
endinterface
module mkBadPorts(interface Vector#(12, Lane) ci, input #(8) ci_11_x output #(8) y);
    assign y = 0;
endmodule
`elsif NESTED_COLLISION
interface Inner;
    input Bit#(8) b;
endinterface
interface Outer;
    interface Inner a;
    input Bit#(8) a_b;
endinterface
module mkBadPorts(interface Outer o output #(8) y);
    assign y = 0;
endmodule
`elsif TWO_INDEX_COLLISION
interface Lane;
    input Bit#(8) x;
endinterface
module mkBadPorts(interface Vector#(2, Vector#(12, Lane)) cv, input #(8) cv_1_11_x output #(8) y);
    assign y = 0;
endmodule
`elsif DUPLICATE
module mkBadPorts(input a output a);
endmodule
`elsif PARAMS_AFTER_NAME
module mkBadPorts #(Integer n) (input #(8) a output #(8) y);
    assign y = a + fromInteger(n);
endmodule
`elsif INOUT_PORT
module mkBadPorts (inout #(8) pad);
endmodule
`else
`ifdef BAD_ATTR
(* always_ready="missing" *)
`elsif BAD_CLOCK
(* clock_prefix="with.dot" *)
`elsif CLOCK_CLASH
(* clock_prefix="same", reset_prefix="same" *)
`endif
module mkBadPorts(input #(8) x output #(8) y);
`ifdef OVERLAP
    assign y[3:0] = 0;
    assign y[5:2] = x[3:0];
`elsif LOOP
    for (Integer i=0; i<2; i=i+1) assign y[3:0] = 0;
`elsif AFTER_ANY
    assign y = ?;
    assign y = x;
`elsif EARLY
    let unused = y;
    assign y = x;
`elsif EARLY_RULE
    rule early;
        $display(y);
    endrule
    assign y = x;
`elsif READ_RANGE
    assign y[3:0] = x[3:0];
    Bit#(2) early = y[4:3];
    assign y[7:4] = 0;
`elsif DYNAMIC_READ
    assign y[3:0] = x[3:0];
    Bit#(3) index = x[6:4];
    let early = y[index];
    assign y[7:4] = 0;
`elsif DYNAMIC_DRIVE
    Bit#(3) index = x[6:4];
    assign y[index] = 1;
`elsif DYNAMIC_IF
    if (x==0) assign y=x; else assign y=x;
`elsif IMPLICIT
    FIFO#(Bit#(8)) f <- mkFIFO;
    assign y = f.first;
`elsif INPUT
    x = 0;
`elsif SHADOW
    let y = x;
`elsif TUPLE
    let {y, z} = tuple2(x,x);
`elsif RULE_LOCAL
    rule tick;
        let y = x;
        $display(y);
    endrule
`elsif METHOD
    method y = x;
`elsif RETURN
    return ?;
`endif
endmodule
`endif

endpackage
