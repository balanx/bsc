package NativeFacadeUse;

`ifdef RELAY
import NativeFacadeRelay::*;
`else
import NativeFacade::*;
`endif

// Only the interface of the exported module should come through.
`ifdef HIDDEN
typedef MkBarIfc#(8) Hidden;
`endif

module mkFacadeUse (input #(8) x output #(8) z);
`ifdef INFER
    let u <- mkBar;
`elsif GENERIC
`ifdef LET
    let u <- mkBar#(8);
`else
    MkBarIfc#(8) u <- mkBar;
`endif
`elsif LOCAL_ALIAS
    MkBarIfc#(8) u <- mkLocal8;
`elsif BAR
`ifdef LET
    let u <- mkBar8;
`else
    MkBarIfc#(8) u <- mkBar8;
`endif
`elsif LET
    let u <- mkFoo;
`else
    MkFooIfc u <- mkFoo;
`endif
    assign u.a = x;
    assign z = u.y;
endmodule

`ifdef WHOLE
// A type argument through the facade still names the declaration.
module mkFacadeBar (input #(8) x output #(8) z);
    let v <- mkBar#(8);
    assign v.a = x;
    assign z = v.y;
endmodule
`endif

endpackage
