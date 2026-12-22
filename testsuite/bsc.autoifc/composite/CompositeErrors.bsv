package CompositeErrors;

import GetPut::*;
import StreamIO::*;
import Vector::*;
import PortProtocol::*;
import PortChildren::*;
import PortOld::*;

`ifdef AUTO_CONNECT
import Connectable::*;
`endif
`ifdef GUARDED
import FIFO::*;
`endif

`ifdef REG_FIELD
interface Bad;
    output reg #(8) x;
endinterface
`elsif METHOD
interface Bad;
    input en;
    method Bool peek;
endinterface
`elsif LEGACY_FIELD
interface Bad;
    input en;
    interface Put#(Bool) p;
endinterface
`elsif SUB_FIELDS
interface Bad;
    interface ByteIn d;
    interface Put#(Bool) p;
endinterface
`elsif GENERIC_FIELD
module mkBad(interface Holder#(ByteIn) h);
endmodule
`elsif OLD_PROVIDER
module mkBad(ByteIn);
    return ?;
endmodule
`elsif OLD_METHOD
interface Old;
`ifdef ARGS
    method ByteIn expose(Bool flag);
`elsif ACTION
    method ActionValue#(ByteIn) expose;
`elsif FLIPPED
    method Vector#(2,ByteOut) expose;
`else
    method ByteIn expose;
`endif
endinterface
`ifndef DECL_ONLY
module mkBad(Old);
    return ?;
endmodule
`endif
`elsif OLD_RETURN
module mkBad(input #(8) x output #(8) y);
    let u <- mkTake;
`ifdef NESTED
    module mkInner#(t arg)(Holder#(OldRead#(t)));
        let p <- mkLegacyRead(arg);
        method active = True;
        interface nested = p;
    endmodule
    Holder#(OldRead#(ByteIn)) w <- mkInner(u.d);
    assign w.nested.value.x = x;
`else
    let w <- mkLegacyRead(u.d);
    assign w.value.x = x;
`endif
    assign y = u.y;
endmodule
`elsif METHOD_PARAM
interface Param#(type r);
    method r expose(t arg);
endinterface
module mkParam(Param#(ByteIn));
    method expose(arg) = ?;
endmodule
module mkBad(output y);
    let u <- mkParam;
    assign y = True;
endmodule
`elsif METHOD_POLY
module mkBad(input #(8) x output #(8) y);
    let u <- mkTake;
    let p <- mkOldPoly;
`ifdef HELPER
    ByteIn d = relay(p,u.d);
    assign d.x = x;
`else
    let unused = p.identity(u.d);
    assign u.d.x = x;
`endif
    assign y = u.y;
endmodule
`elsif OLD_NESTED
module mkBad(interface ByteIn src output #(8) y);
`ifdef GENERIC
    module mkInner#(t arg)(t);
        return arg;
    endmodule
    let p <- mkInner(src);
`else
    module mkInner(ByteIn);
        return src;
    endmodule
    ByteIn p <- mkInner;
`endif
    assign y = p.x;
endmodule
`elsif MANUAL_ROOT
module #(type t) (t arg) mkManual(interface t h);
    interface h = arg;
endmodule
module mkBad(input #(8) x output #(8) y);
    let u <- mkTake;
    let v <- mkManual#(MkTakeIfc)(u);
    assign v.h.d.x = x;
    assign y = v.h.y;
endmodule
`elsif EMPTY_CHOICE
module mkEmptySide(interface Vector#(0,ByteIn) v output y);
    assign y = True;
endmodule
module mkBad(input sel interface Vector#(0,ByteIn) a,b output y);
    let u <- mkEmptySide;
`ifdef REVERSE
    let p = !sel ? a : u.v;
`elsif INDEX
    Vector#(2,Vector#(0,ByteIn)) rows = replicate(u.v);
    rows[0] = a;
    let p = rows[pack(sel)];
`else
    let p = sel ? u.v : a;
`endif
    p <> b;
    assign y = u.y;
endmodule
`elsif EMPTY_GROUP
module (Vector#(0,ByteIn) p, Vector#(0,ByteIn) q) mkCheck(output y);
    p <> q;
    assign y = True;
endmodule
module mkBad(interface Vector#(0,ByteIn) a,b output y);
    let {p,q} = tuple2(a,b);
`ifdef PARAM
    let u <- mkCheck(p,q);
    assign y = u.y;
`else
    p <> q;
    assign y = True;
`endif
endmodule
`elsif EMPTY_ELEMENT
module mkBad(interface Vector#(0,ByteIn) a interface Vector#(0,LinkOut#(Bit#(8))) b);
    a <> b;
endmodule
`elsif INFER_CONFLICT
module mkBad(interface StreamIn#(Bit#(8)) a interface StreamOut#(Bit#(4)) b);
    let u <- mkPass;
    a <> u.si;
    u.so <> b;
endmodule
`elsif INFER_MISSING
module mkBad(input a);
    let u <- mkPass;
    let v <- mkPass;
    u.so <> v.si;
endmodule
`elsif INFER_OWNER
// mkSlice's ifc is fixed only by a connection that tells whether the other
// end belongs to this module or to an instance. A function result or a
// destructured tuple does not; an alias of the instance does.
module mkBad(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    let w <- mkSlice;
`ifdef VIA_ALIAS
    let p = w;
    p = w;
    p.up <> si;
`elsif VIA_FUNCTION
    function ifc upOf(MkSliceIfc#(ifc) m) = m.up;
    upOf(w) <> si;
`else
    match {.a, .b} = tuple2(w.up, w.down);
    a <> si;
`endif
`ifdef KNOWN
    w.down <> so;
`else
    assign so.x = 0;
    assign so.valid = False;
`endif
endmodule
`elsif OLD_GENERIC
module mkBad(input #(8) x output #(8) y);
    let u <- mkTake;
`ifdef OLD_VECTOR
    let p <- mkLegacyVec(replicate(u.d));
    assign p[0].x = x;
`elsif OLD_HOLDER
    let p <- mkLegacyMix(u.d);
    assign p.nested.x = x;
`else
    let p <- mkLegacy(u.d);
    assign p.x = x;
`endif
    assign y = u.y;
endmodule
`elsif MANUAL
module mkBad(interface ByteIn src);
    interface src = ?;
endmodule
`elsif LEGACY_PORT
module mkBad(interface Put#(Bit#(8)) p);
endmodule
`elsif COLLISION
module mkBad(interface Vector#(2,ByteIn) ci input #(8) ci_0_x);
endmodule
`elsif NOMINAL
interface Other;
    input #(8) x;
endinterface
module mkBad(interface ByteIn src interface Flipped#(Other) dst);
    src <> dst;
endmodule
`elsif WIDTH
module mkBad(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(4)) so);
    si <> so;
endmodule
`elsif LENGTH
module mkBad(interface Vector#(2,ByteIn) src interface Vector#(3,ByteOut) dst);
`ifdef ASSIGN
    assign dst = src;
`else
    dst <> src;
`endif
endmodule
`elsif SAME_SIDE
module mkBad(interface ByteIn a,b);
    a <> b;
endmodule
`elsif WRONG
module mkBad(interface ByteIn src interface ByteOut dst);
    assign src = dst;
endmodule
`elsif LOCAL
module mkBad(interface ByteIn src interface ByteOut dst);
`ifdef EARLY
    let x = dst.x;
    assign dst = src;
`elsif OVERLAP
    dst <> src;
    assign dst.x[2:0] = 0;
`elsif GUARDED
    FIFO#(Bit#(8)) f <- mkFIFO;
    assign dst.x = f.first;
`else
    assign src.x = 0;
    assign dst = src;
`endif
endmodule
`elsif STREAM
module mkBad(input en interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
`ifdef CONNECT
    mkConnection(si,so);
`elsif DYNAMIC_IF
    let u <- mkPipe;
    if (en) si <> u.si;
    else si <> u.si;
    u.so <> so;
`else
    assign so = si;
`endif
endmodule
`elsif DYNAMIC
module mkBad(input #(1) sel interface Vector#(2,StreamIn#(Bit#(8))) ci);
    let u <- mkPipe;
`ifdef SWAP
    u.si <> ci[sel];
`elsif ALIAS
    let p = ci[sel];
    p <> u.si;
`else
    ci[sel] <> u.si;
`endif
    assign u.so.ready = True;
endmodule
`elsif WIDE_INDEX
// The two-bit index can reach the third element, unlike mkSlots.
module mkBad(input #(2) sel interface Vector#(2,ByteIn) ci);
    let v <- mkTake;
    Vector#(3,ByteIn) choices = replicate(ci[0]);
    choices[1] = ci[1];
    choices[2] = v.d;
`ifdef READ
    let observed = choices[sel].x;
`endif
    assign v.d = choices[sel];
endmodule
`elsif READ_EDGE
module mkBad(input sel input #(8) x);
    let u <- mkBridge;
    assign u.en = True;
    assign u.load = False;
    assign u.d = 0;
    assign u.si.valid = True;
    assign u.si.x[0] = x[0];
    let unused = readEdge(u.si,sel);
    assign u.si.x[7:1] = x[7:1];
endmodule
`elsif LOCAL_EDGE
module mkBad(input sel input #(8) x output #(8) y);
    assign y[0] = x[0];
    let unused = sel ? y[0] : y[7];
    assign y[7:1] = x[7:1];
endmodule
`elsif BANK
module mkBad(input #(1) sel interface Vector#(2,ByteIn) ci output #(8) y);
    let u <- mkBank;
`ifdef READ_HOLE
    assign u.ci[0].x[3:0] = 0;
    assign u.ci[1].x[3:1] = 0;
    assign y = zeroExtend(u.ci[sel].x[0]);
`elsif READ_WHOLE
    assign u.ci[0].x[3:0] = 0;
    assign u.ci[1].x[3:0] = 0;
    assign y = u.ci[sel].x;
`else
`ifdef BEFORE
    assign u.ci[1].x[3:0] = 0;
    ci <> u.ci;
`else
    u.ci <> ci;
    assign u.ci[1].x[3:0] = 0;
`endif
    assign y = u.y;
`endif
endmodule
`else
module mkBad(input #(1) sel interface ByteIn src output #(8) y);
    let u <- mkTake;
    let h = u.d;
`ifdef REPLICATE
    Vector#(2,ByteIn) refs = replicate(h);
    let p = refs[sel];
    assign p.x = 0;
`elsif VECTOR_ALIAS
    Vector#(2,ByteIn) refs = replicate(h);
    let v <- mkTake;
    refs[0] = v.d;
    assign refs[0].x = 0;
    assign v.d.x = 1;
`elsif HELPER
    assign h.x[3:1] = 0;
    let unused = readLow(h);
    assign h.x[0] = 1;
`elsif INDEX
    Integer offset = 0;
    assign h.x[0] = 0;
    let unused = readAt(h,offset);
    assign h.x[1] = 1;
`elsif RULE_READ
    rule observe;
        let p = h;
        $display(p.x);
    endrule
    assign u.d = src;
`elsif GUARD
    Maybe#(ByteIn) m = tagged Valid h;
    rule observe (m matches tagged Valid .p &&& p.x == 0);
        $display("ok");
    endrule
    assign u.d = src;
`else
    h <> src;
    assign u.d = src;
`endif
    assign y = u.y;
endmodule
`endif

endpackage
