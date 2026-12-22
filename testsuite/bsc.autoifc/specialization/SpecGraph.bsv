package SpecGraph;

module (Integer n) mkTree(input #(8) x output #(8) y);
    if (n == 0)
        assign y = x + 1;
    else begin
        let a <- mkTree(n-1);
        let b <- mkTree(n-1);
        assign a.x = x;
        assign b.x = x + 1;
        assign y = a.y + b.y;
    end
endmodule

module (Reg#(Bit#(8)) r) mkInline(input #(8) x output #(8) y);
    let t <- mkTree(1);
    assign t.x = x + r;
    assign y = t.y;
endmodule

module mkShort(input #(8) x output #(8) y);
    Reg#(Bit#(8)) r <- mkReg(0);
    let tap <- mkInline(r);
    assign tap.x = x;
    assign y = tap.y;
endmodule

module mkDeep(input #(8) x output #(8) y);
`ifdef LONG_FIRST
    let first <- mkShort;
    let second <- mkTree(1);
`else
    let first <- mkTree(1);
    let second <- mkShort;
`endif
    assign first.x = x;
    assign second.x = first.y;
    assign y = second.y;
endmodule

module (Integer k) mkAgain(output #(8) y);
`ifdef VIA_INLINE
    Reg#(Bit#(8)) r <- mkReg(0);
    let next <- mkPass(r);
`else
    let next <- mkAgain(k);
`endif
    assign y = next.y;
endmodule

module (Reg#(Bit#(8)) r) mkPass(output #(8) y);
    let back <- mkAgain(3);
    assign y = back.y + r;
endmodule

module mkCycle(output #(8) y);
    let a <- mkAgain(3);
    assign y = a.y;
endmodule

`ifdef MIDDLE
`ifndef INLINE_OLD
(* synthesize *)
`endif
module mkOld(MkTreeIfc);
    let t <- mkTree(0);
    return t;
endmodule

module mkAbove(input #(8) x output #(8) y);
    let u <- mkOld;
    assign u.x = x;
    assign y = u.y;
endmodule
`endif

endpackage
