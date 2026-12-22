package NativeMissing;

typedef struct { Bit#(4) hi; Bool valid; } Field deriving (Bits);
typedef struct { Maybe#(Bit#(4)) maybeData; Bit#(4) lo; } TaggedField deriving (Bits);

module mkNativeMissing (
    input #(4) x
    output #(8) y, z
    output flag
    output Field f
    output TaggedField t
);
    assign y[3:0] = x;
    assign z[7:4] = ?;
    assign z[3:0] = x;
    assign f.valid = True;
    assign t.lo = x;
endmodule

endpackage
