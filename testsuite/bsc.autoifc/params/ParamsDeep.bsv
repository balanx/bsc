package ParamsDeep;

// Provisos are added up a chain of generic modules of any depth in one
// pass of the type checker (syntax.md 4.2). A child needs Bits.
module #(type t) mkCarry (input t d output #(8) y);
    assign y = 0;
endmodule

module #(type t) mkLevel1 (output #(8) y);
    let c <- mkCarry#(t);
    assign c.d = ?;
    assign y = c.y;
endmodule

module #(type t) mkLevel2 (output #(8) y);
    let c <- mkLevel1#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel3 (output #(8) y);
    let c <- mkLevel2#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel4 (output #(8) y);
    let c <- mkLevel3#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel5 (output #(8) y);
    let c <- mkLevel4#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel6 (output #(8) y);
    let c <- mkLevel5#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel7 (output #(8) y);
    let c <- mkLevel6#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel8 (output #(8) y);
    let c <- mkLevel7#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel9 (output #(8) y);
    let c <- mkLevel8#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel10 (output #(8) y);
    let c <- mkLevel9#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel11 (output #(8) y);
    let c <- mkLevel10#(t);
    assign y = c.y;
endmodule

module #(type t) mkLevel12 (output #(8) y);
    let c <- mkLevel11#(t);
    assign y = c.y;
endmodule

module mkDeepTop (output #(8) y);
    let a <- mkLevel12#(Bool);
    assign y = a.y;
endmodule

`ifdef BROKEN
// An unrelated type error is reported once, also with -continue-after-errors.
module mkBroken (output #(8) y);
    Bool b = 3;
    assign y = 0;
endmodule
`endif

endpackage
