package NativeBoundary;

import NativeParamsLib::*;
import Vector::*;

typedef struct { Bit#(2) a; Bit#(1) b; } Coupled;
instance Bits#(Coupled,3);
    function Bit#(3) pack(Coupled v) = {v.a,v.b ^ v.a[1] ^ v.a[0]};
    function Coupled unpack(Bit#(3) v) = Coupled {a:v[2:1], b:v[0] ^ v[2] ^ v[1]};
endinstance

// Reversible encoding. Bit 2 controls the encoding of the low two bits.
typedef struct { Bit#(3) f; Bit#(1) b; } Encoded;
function Bit#(3) flipLow(Bit#(3) x);
    return {x[2], x[2] == 1 ? ~x[1:0] : x[1:0]};
endfunction
instance Bits#(Encoded,4);
    function Bit#(4) pack(Encoded v) = {flipLow(v.f),v.b};
    function Encoded unpack(Bit#(4) v) = Encoded{f:flipLow(v[3:1]),b:v[0]};
endinstance

module mkEncoded(output Encoded whole, fields);
    assign whole = Encoded{f:5, b:1};
`ifdef SPLIT_FIELD
    assign fields.f[2] = 1;
    assign fields.f[1:0] = 1;
`else
    assign fields.f = 5;
`endif
    assign fields.b = 1;
endmodule

typedef struct { Reg#(Bit#(8)) a; Bit#(8) b; } Mixed;
module (Mixed p) mkMixedRecord(output #(8) y);
    assign y = p.a + p.b;
endmodule
module (Vector#(2,Mixed) p) mkMixedVector(output #(8) y);
    assign y = p[0].b; // A dynamic value in p[1] is still an error.
endmodule
module (Tuple2#(Reg#(Bit#(8)),Bit#(8)) p) mkMixedTuple(output #(8) y);
    assign y = tpl_2(p);
endmodule

module mkWrapper(MkIdentityIfc#(Bit#(8)));
    let v <- NativeParamsLib::mkIdentity#(Bit#(8));
    return v;
endmodule

`ifdef PACKAGE_MODULE
module mkIdentity(MkIdentityIfc#(Bit#(8)));
    let v <- mkWrapper;
    return v;
endmodule
`endif

module mkBoundary(input #(8) x output #(8) y output Coupled z);
    Reg#(Bit#(8)) r <- mkReg(1);
    Maybe#(Bit#(8)) v = tagged Valid 123;
    Bit#(3) j = zeroExtend(x[1:0]);
    Mixed cfg = Mixed{a:r,b:3};
    Vector#(2,Mixed) configs = replicate(cfg);
`ifdef FIELD
    assign z.a = x[1:0];
    assign z.b = 0;
`elsif FIELD_REVERSE
    assign z.b = 0;
    assign z.a = x[1:0];
`else
    assign z = Coupled{a:x[1:0],b:0};
`endif
`ifdef INPUT_ARG
    let m <- mkMixedRecord(Mixed{a:r,b:x});
    assign y = m.y;
`elsif REG_ARG
    let m <- mkMixedRecord(Mixed{a:r,b:r._read});
    assign y = m.y;
`elsif VECTOR_ARG
    configs[1].b = x;
    let m <- mkMixedVector(configs);
    assign y = m.y;
`elsif TUPLE_ARG
    let m <- mkMixedTuple(tuple2(r,x));
    assign y = m.y;
`elsif SHADOW_IF
    if (v matches tagged Valid .x) y = x; else y = 0;
`elsif SHADOW_CASE
    case (v) matches
        tagged Valid .x: y = x;
        default: y = 0;
    endcase
`elsif SHADOW_RULE
    rule bad (v matches tagged Valid .x);
        $display(x);
    endrule
    y = x;
`elsif LOCAL_MODULE
    let mkIdentity = mkWrapper;
    let m <- mkIdentity#(Bit#(8));
    assign m.x = x;
    assign y = m.y;
`elsif PACKAGE_MODULE
    let m <- mkIdentity#(Bit#(8));
    assign m.x = x;
    assign y = m.y;
`elsif INSTANCE_CALL
    let u <- mkWrapper;
    assign u.x = x;
    assign y = (u.y)();
`elsif CALL
    y = x();
`elsif GROUPED_CALL
    y = (x)();
`elsif ARG_CALL
    y = x(0);
`elsif OUT_CALL
    y = x;
    let t = y();
`elsif BIT_OVERLAP
    assign y[j] = x[6];
    assign y[0] = x[7];
`elsif TWO_DYNAMIC
    assign y[j] = x[6];
    assign y[x[2:0]] = x[7];
`elsif INSTANCE_OVERLAP
    Vector#(2,MkIdentityIfc#(Bit#(8))) us <- replicateM(mkIdentity);
    assign us[x[0]].x = x;
    assign us[0].x = 1;
    assign y = us[1].y;
`elsif EARLY_SLICE
    assign y[3:0] = x[3:0];
    Bit#(2) t = y[j+1:j];
    assign y[7:4] = x[7:4];
`elsif DRIVE_SLICE
    assign y[j+1:j] = x[1:0];
`else
    let mkIdentity = mkWrapper;
    let u <- NativeParamsLib::mkIdentity#(Bit#(8));
    let m <- mkMixedVector(configs);
    let p <- mkMixedRecord(cfg);
    let t <- mkMixedTuple(tuple2(r,8'd1));
    let a = (x);
    assign u.x = a();
    assign y = u.y + m.y + p.y + t.y + zeroExtend(z.b);
`endif
endmodule

endpackage
