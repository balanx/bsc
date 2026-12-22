package SpecContext;

import ModuleContext::*;

module mkCompute(output #(8) y);
    assign y = 3;
endmodule

module mkCtx(MkComputeIfc);
    match {.s,.r} <- runWithContext(3, mkCompute);
    return r;
endmodule

endpackage
