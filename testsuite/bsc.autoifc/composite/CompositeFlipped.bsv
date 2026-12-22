package CompositeFlipped;

// Flipped#(t) needs an interface of native ports (syntax.md 4.4). Another type is
// reported once, by the type, without the internal class behind Flipped.
interface Link;
    input Bit#(8) x;
    output Bool ok;
endinterface

module #(type ifc) mkSlice(interface ifc a, interface Flipped#(ifc) b output #(8) y);
    a <> b;
    assign y = 0;
endmodule

module mkFlippedTop(output #(8) y);
`ifdef REG
    let u <- mkSlice#(Reg#(Bit#(8)));
`elsif FUN
    let u <- mkSlice#(function Bit#(8) f(Bit#(8) v));
`elsif PLAIN
    let u <- mkSlice#(Bit#(8));
`else
    let u <- mkSlice#(Link);
    assign u.a.x = 1;
    assign u.b.ok = True;
`endif
    assign y = u.y;
endmodule

endpackage
