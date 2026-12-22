package CompositeInference;

import Vector::*;
import StreamIO::*;
import PortProtocol::*;
import PortChildren::*;
import PortOld::*;

interface InWord#(numeric type w);
    input #(w) x;
endinterface

module #(numeric n, numeric w) mkWords(interface Vector#(n,InWord#(w)) a
                                       interface Vector#(n,Flipped#(InWord#(w))) b);
    assign b = a;
endmodule

// Infer the payload and a whole interface across imported instances.
// Connect the intermediate link before either end has a concrete type.
module mkInferChain(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    let u <- mkPass;
    let v <- mkPass;
    let w <- mkSlice;
    u.so <> v.si;
    v.so <> w.up;
    u.si <> si;
    so <> w.down;
endmodule

// A one-way connection constrains the length and the element width.
module mkInferWords(interface Vector#(2,InWord#(7)) a
                    interface Vector#(2,Flipped#(InWord#(7))) b);
    let u <- mkWords;
    let v <- mkWords;
    assign v.a = u.b;
    assign u.a = a;
    assign b = v.b;
endmodule

// A drive of u.up preserves u's ownership. Only the connection from
// the sibling instance supplies the type of v's entire interface.
module mkInferSibling(interface ByteIn a);
    Clock c <- exposeCurrentClock;
    let u <- mkSlice#(ByteIn);
    assign u.up = a;
    let v <- mkSlice(clocked_by c);
    u.down <> v.up;
endmodule

// The tuple captures the local root before r refers to an instance.
module mkOwnRoot(interface MkTakeIfc a,c interface Flipped#(MkTakeIfc) b,d
                 output #(8) y);
    let u <- mkTake;
    MkTakeIfc r = a;
    let saved = tuple2(r,a);
    r = u;
    let {p,q} = saved;
    p <> b;
    if (True) q = c;
    d <> q;
    assign r.d = a.d;
    assign y = r.y;
endmodule

module (Vector#(0,ByteIn) p, Vector#(0,ByteOut) q) mkEmptyParam(output y);
    p <> q;
    assign y = True;
endmodule

typedef Vector#(0,ByteIn) EmptyRow;
// a.elem has no physical pin. Its internal reference must not shadow a_elem.
module mkEmptyChild(interface Vector#(2,EmptyRow) rows
                    interface Shell#(EmptyRow) a input a_elem output y);
    assign y = a_elem;
endmodule

module mkEmptyGroups(input sel interface Vector#(0,ByteIn) a interface Vector#(0,ByteOut) b
                     interface Shell#(Vector#(0,ByteIn)) c
                     interface Flipped#(Shell#(Vector#(0,ByteIn))) d output y);
    let {p,q} = tuple2(a,b);
    let u <- mkEmptyParam(p,q);
    let v <- mkEmptyChild;
    v.a.elem <> a;
    assign v.a_elem = sel;
    c <> d;
    let sameSide = sel ? v.rows[0] : v.rows[1];
    sameSide <> a;
    v.rows[pack(sel)] <> a;
    assign y = u.y && (v.y == sel);
endmodule

// A legacy module may forward a generated root even in a local scope.
module mkForwardRoot(interface ByteIn a output #(8) y);
    module mkWrapper(MkTakeIfc);
        let u <- mkTake;
        return u;
    endmodule
    let w <- mkWrapper;
    assign w.d = a;
    assign y = w.y;
endmodule

module mkLegacyData(input #(8) x output #(8) y);
    let v <- mkLegacyRead(x);
    let p <- mkOldPoly;
    assign y = relay(p,v.value);
endmodule

endpackage
