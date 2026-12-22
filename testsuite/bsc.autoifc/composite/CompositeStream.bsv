package CompositeStream;

import StreamIO::*;

// A stage may accept another token while the current one is consumed.
module #(type t) mkBuffer(interface StreamIn#(t) si interface StreamOut#(t) so);
    reg full = False;
    reg t payload;
    let free = !full || so.ready;
    assign si.ready = free;
    assign so.valid = full;
    assign so.x = payload;
    rule advance (free);
        full <= si.valid;
        if (si.valid) payload <= si.x;
    endrule
endmodule

module mkElastic(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    let a <- mkBuffer#(Bit#(8));
    let b <- mkBuffer#(Bit#(8));
    a.si <> si;
    a.so <> b.si;
    so <> b.so;
endmodule

endpackage
