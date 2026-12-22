package PortChildren;

import Vector::*;
import PortProtocol::*;
import StreamIO::*;

export mkTake, mkBank, mkPass, mkPipe, mkSlice, mkBridge;

(* no_default_reset *)
module mkTake(interface ByteIn d output #(8) y);
    assign y = d.x;
endmodule

(* no_default_reset *)
module mkBank(interface Vector#(2,ByteIn) ci output #(8) y);
    assign y = ci[0].x ^ ci[1].x;
endmodule

(* no_default_reset *)
module #(type t) mkPass(interface StreamIn#(t) si interface StreamOut#(t) so);
    assign so.valid = si.valid;
    assign so.x = si.x;
    assign si.ready = so.ready;
endmodule

(* no_default_reset *)
module mkPipe(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    assign so.valid = si.valid;
    assign so.x = si.x + 1;
    assign si.ready = so.ready;
endmodule

(* no_default_reset *)
module #(type ifc) mkSlice(interface ifc up interface Flipped#(ifc) down);
    up <> down;
endmodule

module mkBridge(input en input load input #(8) d interface Link#(Bit#(8)) si);
    Reg#(Bit#(8)) r <- mkReg(0);
    rule update (load && r != 255);
        r <= d;
    endrule
    assign si.ready = en && si.valid && si.x == r;
endmodule

endpackage
