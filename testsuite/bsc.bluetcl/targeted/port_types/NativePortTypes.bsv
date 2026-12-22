package NativePortTypes;
import Vector::*;

typedef struct { Bit#(3) hi; Bit#(5) lo; } Payload deriving (Bits);

interface Link;
    input Payload d;
    output Bool valid;
endinterface

interface Legacy;
    method Action load(Bit#(8) data);
    (* result = "seen" *)
    method Bit#(8) peek;
    (* always_ready *)
    method Bit#(8) plain;
endinterface

module mkNativePorts(input Vector#(2,Bit#(4)) words output #(8) bits
                     output reg #(8) count = 0
                     interface Vector#(2,Link) a interface Flipped#(Link) b);
    assign bits = pack(words);
    assign a[0].valid = b.valid;
    assign a[1].valid = a[0].d.hi == 3;
    assign b.d = a[1].d;
endmodule

module mkOnlyOutput(output #(8) result);
    assign result = 8'hA5;
endmodule

module mkVectorPins(input Vector#(2,Bit#(4)) lanes input #(8) wordIn
                    output Vector#(2,Bit#(4)) parts output #(8) wordOut);
    assign wordOut = pack(lanes);
    assign parts = unpack(wordIn);
endmodule

module mkLinkPair(interface Vector#(2,Link) rx interface Vector#(2,Flipped#(Link)) tx);
    rx <> tx;
endmodule

module mkLinkParent(interface Vector#(2,Link) a interface Vector#(2,Flipped#(Link)) b);
    let u <- mkLinkPair;
    u.rx <> a;
    u.tx <> b;
endmodule

// Same field widths and total size as a derived encoding, reversed order.
typedef struct { Bit#(4) a; Bit#(4) b; } Swap;
instance Bits#(Swap, 8);
    function Bit#(8) pack(Swap v) = { v.b, v.a };
    function Swap unpack(Bit#(8) v) = Swap { a: v[3:0], b: v[7:4] };
endinstance
typedef Swap Raw;
typedef struct { Raw custom; Payload standard; } Frame deriving (Bits);

module mkEncoding(input Frame f input #(8) wordIn output Frame g output #(8) seen);
    assign seen = { f.custom.a, f.custom.b };
    assign g = Frame { custom: Swap { a: wordIn[7:4], b: wordIn[3:0] }, standard: f.standard };
endmodule

// Using this declaration for mkOnlyOutput must fail before writing a wrapper.
interface WrongDirection;
    input #(8) result;
endinterface
endpackage
