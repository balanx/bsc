package SpecAlias;

export mkExample_w8;
export mkAliasTop;

module #(numeric w, type t) (Integer depth) mkExample (
    input  #(w)     a
    input  t        tag
    output reg #(w) q = 0
    output #(w)     y
    output t        echo
);
    assign y = a + fromInteger(depth);
    assign echo = tag;
    rule tick; q <= a; endrule
endmodule

// Fixed names for configurations of mkExample.
module mkExample_w8 = mkExample #(8, Bool)(16);
module mkExample_w4 = mkExample#(4, Bit#(2))(3);

// The configuration written out is a different module from the alias.
module mkAliasTop (input #(8) x output #(8) y1, y2);
    let a <- mkExample_w8;
    let b <- mkExample#(8, Bool)(16);
    assign a.a = x;
    assign a.tag = True;
    assign b.a = x;
    assign b.tag = False;
    assign y1 = a.y;
    assign y2 = b.y;
endmodule

endpackage
