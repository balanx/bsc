package NativeParams;

import NativeParamsLib::*;
import Vector::*;

typedef TAdd#(3,5) Width;

module #(numeric w) mkStage(input #(w) x output #(w) y);
    let stage <- mkOffset#(w)(2);
    assign stage.a = x;
    assign y = stage.y;
endmodule

// Type arguments on a module expression passed to an old-style module.
module mkFactory#(module#(MkOffsetIfc#(8)) m)(MkOffsetIfc#(8));
    let u <- m;
    return u;
endmodule

module (function Bit#(8) f(Bit#(8) a) MkOffsetIfc#(8) u)
       mkTap(input #(8) x output #(8) y);
    assign u.a = f(x);
    assign y = u.y;
endmodule

function Bit#(8) inc(Bit#(8) a) = a + 1;

module mkNativeParams(input #(8) x output #(8) y, copy, z, n, bits, sel, sum);
    Clock c <- exposeCurrentClock;
    Reset r <- exposeCurrentReset;
    let mix <- mkMixed(c, r, clocked_by c, reset_by r);

    let a <- mkStage#(Width);
    let b <- mkOffset(3);
    MkOffsetIfc#(8) d <- mkOffset(4);
    let {p,q} = tuple2(a,b);
    assign p.x = x;
    assign q.a = p.y;
    assign d.a = peek(q);
    assign y = d.y + q.y;

    let id1 <- mkIdentity;
    let id2 <- mkIdentity#(Bit#(TAdd#(4,4)));
    assign id1.x = x;
    assign id2.x = id1.y;
    assign copy = id2.y;

    let t <- mkTag#(8,Bit#(8),"ok")(4,True);
    assign t.a = x;
    assign n = t.tag;
    let f <- mkFactory(mkOffset#(8)(7));
    let tap <- mkTap(inc, f);
    assign tap.x = t.result;
    assign z = tap.y;

    Vector#(3,MkOffsetIfc#(8)) us <- replicateM(mkOffset#(8)(1));
    assign us[0].a[3:0] = x[3:0];
    let lo = readLow(us[0]);
    assign us[0].a[7:4] = lo;
    assign us[1].a = x + 1;
    assign sel = us[x[0]].a;
    assign us[2].a = 0;
    assign bits = us[0].y;

    Bit#(8) acc = 0;
    for (Integer i=0; i<3; i=i+1) begin
        let u <- mkOffset#(8)(i+1);
        assign u.a = x;
        acc = acc + u.y;
    end
    assign sum = acc;
endmodule

endpackage
