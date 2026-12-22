package NativeScopes;

import Vector::*;

typedef struct { Bit#(4) a; Bit#(4) b; } Pair;
instance Bits#(Pair,8);
    function Bit#(8) pack(Pair d) = { ~d.a, d.b };
    function Pair unpack(Bit#(8) d) = Pair {a: ~d[7:4], b:d[3:0]};
endinstance

module mkScopes(input #(8) x output #(8) y output Pair z
                output Vector#(2,Maybe#(Bit#(8))) items);
    assign z.a = x[3:0];
`ifdef REPEAT
    assign z.a = x[7:4];
`endif
    assign z.b = z.a;
    assign items[0] = tagged Valid x;
    assign items[1] = tagged Invalid;
    assign y[3:0] = x[3:0];
    function Bit#(1) pick(Bit#(2) i) = y[i];
    rule check;
        for (Integer i=0; i<4; i=i+1) $display(y[i], pick(x[1:0]));
    endrule
    Maybe#(Integer) m = tagged Valid 2;
    if (m matches tagged Valid .j &&& j == 2) assign y[7:4] = y[3:0];
endmodule

endpackage
