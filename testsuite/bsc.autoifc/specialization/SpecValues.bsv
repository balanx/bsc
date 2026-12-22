package SpecValues;

import Vector::*;

typedef struct { Bit#(8) x; Integer d; Bool flag; } Config;
typedef struct { Bit#(8) x; } ByteRec deriving (Bits);

module (String s, Real f, Vector#(2,Config) v) mkRecord(output #(8) y);
    assign y = v[0].x + fromInteger(v[1].d);
endmodule

module (Int#(4) i, UInt#(7) j, Bit#(8) k, Bool b) mkScalar(output #(8) y);
    assign y = b ? k : 2;
endmodule

module (ByteRec value) mkConfig(output #(8) y);
    assign y = value.x;
endmodule

module (Tuple2#(Bit#(8),Bit#(8)) pair) mkPair(output #(8) y);
    assign y = tpl_2(pair);
endmodule

module (Maybe#(Bit#(8)) m) mkOption(output #(8) y);
    assign y = fromMaybe(0, m);
endmodule

module mkValues(output #(8) y);
    let a <- mkRecord("a|=\n\"\\", 0.1, replicate(Config{x:3,d:2,flag:True}));
    let b <- mkScalar(-3,4,5,False);
    let c <- mkConfig(unpack(0));
    let d <- mkPair(tuple2(1,2));
    let e <- mkOption(tagged Invalid);
    let f <- mkOption(tagged Valid 3);
    assign y = a.y + b.y + c.y + d.y + e.y + f.y;
endmodule

module mkDynamic(input #(8) x output #(8) y);
    let u <- mkPair(tuple2(x,2));
    assign y = u.y;
endmodule

module mkNested(input #(8) x output #(8) y);
    let child <- mkDynamic;
    assign child.x = x;
    assign y = child.y;
endmodule

endpackage
