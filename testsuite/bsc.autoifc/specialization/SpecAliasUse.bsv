package SpecAliasUse;

import SpecAlias::*;

// Only the alias is exported. Its export includes the target's interface.
module mkAliasUse (input #(8) x output #(8) y);
    let u <- mkExample_w8;
    assign u.a = x;
    assign u.tag = False;
    assign y = u.y + u.q;
endmodule

endpackage
