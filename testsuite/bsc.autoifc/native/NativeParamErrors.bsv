package NativeParamErrors;

import NativeParamsLib::*;
import Vector::*;

typedef struct { Bit#(8) a; Integer b; } Config;
typedef struct { MkOffsetIfc#(8) p; } Box;

module (Config c) mkUnused(output #(8) z);
    assign z = 0;
endmodule

module #(string mode) mkPhantom(output flag);
    assign flag = stringOf(mode) == "yes";
endmodule

`ifdef UNDECLARED
module #(type t) mkBadType(output #(w) z) provisos(Bits#(t,w));
    z = 0;
endmodule
`elsif DUPLICATE
module (Integer d Integer d) mkBadType(output x);
    assign x = False;
endmodule
`elsif OMIT_TYPE
module (Integer d, e) mkBadType(output x);
    assign x = False;
endmodule
`endif

module mkBadParams(input #(8) x output #(8) y);
`ifdef UNKNOWN
    let u <- mkPhantom;
    assign y = u.flag ? x : 0;
`elsif WIDTH
    let u <- mkOffset(1);
    assign y = x;
`elsif VALUE_AS_TYPE
    Integer w = 8;
    let u <- mkOffset#(w)(1);
    assign y = u.y;
`elsif PARTIAL
    let u <- mkTag#(8, Bit#(8))(1, True);
    assign y = u.tag;
`elsif OLD
    Reg#(Bit#(8)) r <- mkReg#(0);
    assign y = r;
`elsif DYNAMIC
    let u <- mkUnused(Config {a: x, b: 1});
    assign y = u.z;
`elsif DYNAMIC_INTEGER
    let u <- mkOffset#(8)(x == 0 ? 1 : 2);
    assign u.a = x;
    assign y = u.y;
`else
    let u <- mkOffset#(8)(2);
`ifdef PEEK
    let unused = peek(u);
`elsif LOCAL
    function Bit#(8) getA(MkOffsetIfc#(8) p) = p.a;
    let unused = getA(u);
`elsif LOW
    assign u.a[2:0] = 0;
    let unused = readLow(u);
`elsif TUPLE
    let {p,q} = tuple2(u,u);
    let unused = p.a;
`elsif READ_ONLY
    let {p,q} = tuple2(u,u);
    assign p.y = x;
`elsif RULE
    rule display;
        let p = u;
        $display(p.a);
    endrule
`elsif BOX
    Box b = Box {p:u};
    Box c = x==0 ? b : b;
    assign c.p.a = x;
`elsif LOOP
    assign u.a[0] = 0;
    for (Integer i=0; i<3 && u.a[i]==0; i=i+1) begin
        let z = i;
    end
`endif
    assign u.a = x;
    assign y = u.y;
`endif
endmodule

endpackage
