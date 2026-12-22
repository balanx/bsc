package CompositeDomains;

import StreamIO::*;
import Vector::*;

typedef Vector#(2,StreamIn#(Bit#(8))) Lanes;

// The extra clock and reset are module arguments. They drive internal
// state only: the ports belong to the default clock domain.
module (Clock c2, Integer limit, Reset r2)
       mkLaneBox(interface Lanes up interface Flipped#(Lanes) down);
    up <> down;
    Reg#(Bit#(8)) r <- mkReg(0, clocked_by c2, reset_by r2);
    rule count (r != fromInteger(limit));
        r <= r + 1;
    endrule
endmodule

(* always_ready *)
interface Report;
    method Bit#(8) dataOut;
    method Bool outValid;
    method Bool inReady;
endinterface

// Same specialization, distinct clock/reset actuals, on the same boundary
// as the flipped vector.
module mkDomainParent#(Clock c2, Reset r2, Bit#(8) x, Bool valid, Bool ready)(Report);
    Clock c <- exposeCurrentClock;
    Reset r <- exposeCurrentReset;
    let a <- mkLaneBox(c2,4,r2);
    let b <- mkLaneBox(c,4,r);
    a.down <> b.up;
    for (Integer i = 0; i < 2; i = i+1) begin
        assign a.up[i].x = x + fromInteger(i);
        assign a.up[i].valid = valid;
        assign b.down[i].ready = ready;
    end
    method dataOut = b.down[1].x;
    method outValid = b.down[1].valid;
    method inReady = a.up[1].ready;
endmodule

endpackage
