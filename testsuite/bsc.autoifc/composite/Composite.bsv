package Composite;

import PortProtocol::*;
import PortChildren::*;
import StreamIO::*;
import Vector::*;

(* no_default_reset *)
module mkSelectStream(input #(1) sel interface Vector#(2,StreamIn#(Bit#(8))) ci
                      interface StreamOut#(Bit#(8)) so);
    let u <- mkPipe;
    ci[sel] <> u.si;
    u.so <> so;
endmodule

module mkBridgeGroup(input en interface Link#(Bit#(8)) si);
    let u <- mkBridge;
    assign u.en = en;
    assign u.load = True;
    assign u.d = si.x;
    si <> u.si;
endmodule

// Neither the imported function nor the local conditional reads bit 7
// before the high part is driven. Check both results in simulation.
module mkGuardedRead(input #(8) x output #(8) y output #(1) a,b);
    let u <- mkBridge;
    assign u.en = True;
    assign u.load = False;
    assign u.d = 0;
    assign u.si.valid = True;
    assign u.si.x[0] = x[0];
    assign a = readEdge(u.si,False);
    assign u.si.x[7:1] = x[7:1];
    assign y[0] = x[0];
    assign b = (True ? y[0] : y[7]) ^ 1;
    assign y[7:1] = x[7:1];
endmodule

(* no_default_reset *)
module mkChain(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    let a <- mkPipe;
    let b <- mkPass#(Bit#(8));
    let c <- mkPipe;
    a.si <> si;
    a.so <> b.si;
    c.si <> b.so;
    so <> c.so;
endmodule

(* no_default_reset *)
module mkGeneric(interface Link#(Bit#(8)) si interface LinkOut#(Bit#(8)) so);
    let a <- mkSlice#(Link#(Bit#(8)));
    let b <- mkSlice#(Flipped#(LinkOut#(Bit#(8))));
    si <> a.up;
    a.down <> b.up;
    b.down <> so;
endmodule

(* no_default_reset *)
module mkNested(interface Bus a interface Flipped#(Bus) b);
    a <> b;
endmodule

(* no_default_reset *)
module mkAlias(interface ByteIn src output #(8) a,b);
    let u <- mkTake;
    let v <- mkTake;
    let p = u.d;
    let q = p;
    p = src;
    q <> p;
    Vector#(2,ByteIn) refs = replicate(u.d);
    refs[0] = v.d;
    assign refs[0].x[3:0] = refs[1].x[7:4];
    assign refs[0].x[7:4] = readLow(v.d);
    assign a = u.y;
    assign b = v.y;
endmodule

(* no_default_reset *)
module mkSlots(interface Vector#(2,ByteIn) ci
               interface Flipped#(Vector#(2,ByteIn)) co
               input #(1) sel output #(8) x,y,z);
    let u <- mkBank;
    let v <- mkTake;
    let w <- mkTake;
    let refs = ci;
    refs[0] = w.d;
    if (True) refs[0] <> ci[0];
    else ci[0] <> ci[1];
    for (Integer i = 0; i < 2; i = i+1) begin
        if (i == 0) assign co[i].x = w.y;
        else assign co[i] = ci[i];
        assign u.ci[i] = ci[i];
    end
    // A one-bit index cannot reach the undriven sink at position 2.
    Vector#(3,ByteIn) choices = replicate(ci[0]);
    choices[1] = ci[1];
    choices[2] = v.d;
    let observed = choices[sel].x;
    assign v.d = choices[sel];
    assign x = u.y;
    assign y = v.y;
    assign z = u.ci[sel].x;
endmodule

(* no_default_reset *)
module mkMany(interface Vector#(2,ByteIn) src output #(8) y);
    let u <- mkBank;
    src <> u.ci;
    assign y = u.y;
endmodule

(* no_default_reset *)
module mkPartial(input #(8) a,b input #(1) sel output #(4) low output #(8) both);
    let u <- mkBank;
    assign u.ci[0].x[3:0] = a[3:0];
    assign u.ci[1].x[3:0] = b[3:0];
    let checked = readAt(u.ci[0],0);
    assign low = u.ci[sel].x[3:0];
    assign u.ci[0].x[7:4] = a[7:4];
    assign u.ci[1].x[7:4] = b[7:4];
    assign both = u.y;
endmodule

(* no_default_reset *)
module mkRebind(input en interface ByteIn src output #(8) y);
    let u <- mkTake;
    let p = u.d;
    let q = p;
    if (en) p = src;
    else p = src;
    q <> p;
    assign y = u.y;
endmodule

(* no_default_reset *)
module mkBits(interface ByteIn src interface ByteOut dst);
    assign dst.x[3:0] = src.x[7:4];
    assign dst.x[7:4] = dst.x[3:0];
endmodule

// Same generic constructor at both levels, and a double flip with
// unresolved element type in the generic module.
(* no_default_reset *)
module #(type t) mkVec(interface Flipped#(Flipped#(Vector#(2,t))) a
                       interface Flipped#(Vector#(2,t)) b);
    a <> b;
endmodule

(* no_default_reset *)
module mkRepeated(interface Vector#(2,Shell#(Shell#(ByteIn))) a
                  interface Flipped#(Vector#(2,Shell#(Shell#(ByteIn)))) b);
    let u <- mkVec#(Shell#(Shell#(ByteIn)));
    a <> u.a;
    b <> u.b;
endmodule

endpackage
