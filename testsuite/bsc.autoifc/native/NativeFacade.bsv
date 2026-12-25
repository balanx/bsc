package NativeFacade;

// Re-exporting a native module also exports its generated interface.
// An alias shares the interface of its target (syntax.md 4.3).
import NativeFacadeLib::*;

`ifdef WHOLE
export NativeFacadeLib::*;
`elsif MODULE
export mkFoo;
`elsif MODULE_IFC
export mkFoo;
export MkFooIfc(..);
`elsif LEGACY
// A same-named legacy wrapper returns the same type.
module mkBar (MkBarIfc#(8));
    let u <- NativeFacadeLib::mkBar#(8);
    return u;
endmodule
export mkBar;
`elsif GENERIC
export mkBar;
`elsif BOTH
export mkBar, mkBar8;
`elsif LOCAL_ALIAS
module mkLocal8 = mkBar#(8);
export mkLocal8;
`elsif ALIAS
export mkBar8;
`elsif ALIAS_IFC
export mkBar8;
export MkBarIfc(..);
`endif

endpackage
