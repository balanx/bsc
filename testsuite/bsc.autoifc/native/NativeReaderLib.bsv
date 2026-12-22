package NativeReaderLib;

export mkReaderLeaf, forwardRef, readAlias, readPair, readWide, readPrefix, readIf, mkCallReader;

module mkReaderLeaf(input #(8) a output #(8) o);
    assign o = a + 1;
endmodule

function MkReaderLeafIfc forwardRef(MkReaderLeafIfc p) = p;

function Bit#(8) readAlias(MkReaderLeafIfc p) = forwardRef(p).a;

function Bit#(8) readPair(MkReaderLeafIfc p);
    let {q, r} = tuple2(p, p);
    return q.a;
endfunction

function Bit#(n) readWide(MkReaderLeafIfc p) provisos(Add#(8, k, n));
    return zeroExtend(p.a);
endfunction

function Bit#(8) readPrefix(MkReaderLeafIfc p, Integer n);
    Bit#(8) result = 0;
    for (Integer i = 0; i < n; i = i + 1)
        result[i] = p.a[i];
    return result;
endfunction

function Bit#(8) readIf(Bool enabled, MkReaderLeafIfc p);
    if (enabled) return readAlias(p);
    else return 0;
endfunction

// The callback must run its checks here even when its result is discarded.
module (function Bit#(8) f(MkReaderLeafIfc q), MkReaderLeafIfc p)
       mkCallReader(output #(8) z);
    let unused = f(p);
    assign z = 0;
endmodule

endpackage
