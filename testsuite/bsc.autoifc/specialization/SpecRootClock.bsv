package SpecRootClock;

// Extra clocks and resets of a root become its clock and reset ports.
module (Clock c2, Reset r2) mkRootDirect (
    input  #(8) d
    output #(8) y
);
    Reg#(Bit#(8)) r <- mkReg(0, clocked_by c2, reset_by r2);
    rule tock; r <= r + 1; endrule
    assign y = d + 1;
endmodule

// Output ports only: the root can be the top level of a simulation.
module mkRootOut (output #(8) y);
    Reg#(Bit#(8)) r <- mkReg(0);
    rule tick; r <= r + 1; endrule
    assign y = r;
endmodule

// Other value parameters still need an alias.
module (Clock c2, Integer n) mkRootValue (output #(8) y);
    assign y = fromInteger(n);
endmodule

endpackage
