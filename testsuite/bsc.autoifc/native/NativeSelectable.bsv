package NativeSelectable;

import NativeReaderLib::*;

// A matching short name does not imply the standard container layout.
// The selected element is the interface, not the type argument Bool.
`ifndef CONTAINER
`define CONTAINER ListN
`endif

typedef struct { MkReaderLeafIfc leaf; t info; } `CONTAINER#(type t);

instance PrimSelectable#(`CONTAINER#(t), MkReaderLeafIfc);
    function MkReaderLeafIfc primSelectFn(Position__ pos, `CONTAINER#(t) box, ix i)
            provisos(PrimIndex#(ix,dx));
        return box.leaf;
    endfunction
endinstance

module mkSelectable(input #(8) x output #(8) y);
    let u <- mkReaderLeaf;
    `CONTAINER#(Bool) box = `CONTAINER {leaf:u, info:False};
`ifdef EARLY
    let unused = box[0].a;
`endif
    assign box[0].a = x;
    assign y = box[0].a;
endmodule

endpackage
