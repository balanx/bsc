package LineEndLib;

// One import or export per line (syntax.md 4.3). A statement can contain
// several items, omit its final ';' and precede an attribute.
import Vector::*;
import FIFO::*
import BuildVector::*, GetPut::*
export Pair(..)
export mkLineEnd
export FIFO::*, GetPut::*;
export Vector::*
(* no_default_reset *)
module mkLineEnd (input #(8) x output #(8) y);
    Vector#(2, Bit#(4)) v = vec(x[3:0], x[7:4]);
    assign y = pack(v);
endmodule

typedef struct { Bit#(4) a; Bit#(4) b; } Pair deriving (Bits, Eq);

endpackage
