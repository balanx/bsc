package CompositeConnect;

import Connectable::*;
import StreamIO::*;

`ifdef LOCAL
module mkConnection#(Bool a, Bool b)(Empty);
endmodule
`endif

// Check name lookup and the library instance at type-check time. Synthesizing
// this pair of RWires alone creates a scheduling cycle in the library rules.
module mkLookup(Empty);
    RWire#(Bool) l <- mkRWire;
    RWire#(Bool) r <- mkRWire;
`ifdef LOCAL
    mkConnection(True, False);
    Connectable::mkConnection(l,r);
`else
    mkConnection(l,r);
`endif
endmodule

module mkConnect(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    si <> so;
endmodule

endpackage
