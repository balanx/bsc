package NativeClosureReads;
import NativeCallbackBox::*;
import NativeClosureLib::*;
import Vector::*;

module mkClosureReads(input #(8) x output #(1) y);
    let u <- mkClosureLeaf;
    Box b = Box {get: readBit(u)};
    let f = make(u);
    let g = wrap(Box {get: f});
    let partial = applyBox(makeBox(u));
    Vector#(2, Box) boxes = replicate(b);
    Maybe#(Reader) saved = tagged Valid f;
    assign u.a[0] = x[0];
`ifdef BOX_UNUSED
    let unused = applyBox(b, 1);
    assign y = 0;
`elsif BOX_OUTPUT
    assign y = applyBox(b, 1);
`elsif RETURN_UNUSED
    let unused = f(1);
    assign y = 0;
`elsif RETURN_OUTPUT
    assign y = f(1);
`elsif BOX_PATTERN
    assign y = unpackBox(b, 1);
`elsif BOX_VECTOR
    assign y = boxes[0].get(1);
`elsif RETURN_BOX
    assign y = makeBox(u).get(1);
`elsif CASE_CAPTURE
    let h = choose(tagged Valid u);
    assign y = h(1);
`elsif CASE_RESULT
    let h = case (saved) matches
        tagged Valid .fn: fn;
        default: zero;
    endcase;
    let unused = h(1);
    assign y = 0;
`elsif CASE_DIRECT
    assign y = (case (True) True: f; False: zero; endcase)(1);
`elsif CASE_BOX
    let selected = case (True) True: b; False: Box {get: zero}; endcase;
    assign y = applyBox(selected, 1);
`elsif CASE_FIELD
    assign y = (case (True) True: b; False: Box {get: zero}; endcase).get(1);
`elsif WRAPPED
    assign y = g(1);
`elsif PARTIAL_BOX
    assign y = partial(1);
`else
    // Creating and storing the closures above does not read anything.
    // The empty map never invokes its callback.
    Vector#(0, Integer) empty = nil;
    let unused = map(g, empty);
    let skipped = choose(tagged Invalid);
    let noRead = case (False) True: f; False: zero; endcase;
    let low = applyBox(b, 0) & f(0) & g(0);
    assign y = low & partial(0) & boxes[0].get(0) & ~skipped(1) & ~noRead(1);
`endif
    assign u.a[7:1] = x[7:1];
endmodule

endpackage
