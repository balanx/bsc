package NativeReaders;

import NativeReaderLib::*;
import NativeReadRelay::*;
import List::*;
import Vector::*;

typedef struct {
    function Bit#(8) read(MkReaderLeafIfc p) callback;
} ReaderBox;

// Keep the selected call as the only statement in this legacy module.
module mkLegacyReader#(Vector#(2, function Bit#(8) read(MkReaderLeafIfc p)) fs,
                       MkReaderLeafIfc p)(Empty);
    let unused = fs[0](p);
endmodule

module mkLegacyBoxReader#(ReaderBox r, MkReaderLeafIfc p)(Empty);
    let unused = applyRead(r.callback, p);
endmodule

function Bit#(8) toByte(Integer n) = fromInteger(n);
function Bool isZero(MkReaderLeafIfc p) = p.a == 0;

interface ReaderGroup;
    input #(8) x;
endinterface

module mkGroupedReader(interface ReaderGroup d output #(8) z);
    assign z = d.x;
endmodule

function Bit#(8) readGroup(ReaderGroup d);
    let {a, b} = tuple2(d, d);
    return a.x;
endfunction

function Bit#(8) readNested(MkReaderLeafIfc p);
    function Bit#(8) inner(MkReaderLeafIfc q) = q.a;
    return inner(p);
endfunction

function Bit#(8) readCase(MkReaderLeafIfc p);
    case (p.a)
        0: return 1;
        default: return 0;
    endcase
endfunction

module mkNativeReaders(input #(8) x output #(8) y);
`ifdef GROUP
    let u <- mkGroupedReader;
    let unused = readGroup(u.d);
    assign u.d.x = x;
    assign y = u.z;
`else
    let u <- mkReaderLeaf;
    let p = forwardRef(u);
    Vector#(2,MkReaderLeafIfc) lanes = Vector::replicate(p);
`ifdef MAP
    let unused = Vector::map(readAlias, lanes);
    assign u.a = x;
    assign y = u.o;
`elsif MAP_PARTIAL
    let f = Vector::map(readAlias);
    let unused = f(lanes);
    assign u.a = x;
    assign y = u.o;
`elsif ZIP
    function Bit#(8) add(MkReaderLeafIfc a, MkReaderLeafIfc b) = a.a + b.a;
    let unused = Vector::zipWith(add, lanes, lanes);
    assign u.a = x;
    assign y = u.o;
`elsif FOLD
    function Bit#(8) add(Bit#(8) a, MkReaderLeafIfc b) = a + b.a;
    let unused = Vector::foldl(add, 0, lanes);
    assign u.a = x;
    assign y = u.o;
`elsif LIST
    let unused = List::map(readAlias, List::cons(p, List::nil));
    assign u.a = x;
    assign y = u.o;
`elsif FIND
    let unused = Vector::find(isZero, lanes);
    assign u.a = x;
    assign y = u.o;
`elsif COUNT
    let unused = Vector::countIf(isZero, lanes);
    assign u.a = x;
    assign y = u.o;
`elsif IF_READ
    Bit#(8) v = 0;
    if (x[0] == 0) v = readAlias(p);
    assign y = v;
    assign u.a = x;
`elsif CASE_READ
    Bit#(8) v = 0;
    case (x[0])
        0: v = p.a;
        default: v = x;
    endcase
    assign y = v;
    assign u.a = x;
`elsif RETURNED
    assign y = readAlias(p);
    assign u.a = x;
`elsif UNUSED
    let unused = readAlias(p);
    assign u.a = x;
    assign y = u.o;
`elsif PAIR
    let unused = readPair(p);
    assign u.a = x;
    assign y = u.o;
`elsif CALLBACK
    let f = readAlias;
    let c <- mkCallReader(f, p);
    assign u.a = x;
    assign y = c.z;
`elsif NESTED
    let unused = readNested(p);
    assign u.a = x;
    assign y = u.o;
`elsif PARTIAL
    let f = readPrefix(p);
    let unused = f(1);
    assign u.a = x;
    assign y = u.o;
`elsif RELAY
    let unused = applyRead(readAlias, p);
    assign u.a = x;
    assign y = u.o;
`elsif LEGACY_VECTOR
    Vector#(2, function Bit#(8) read(MkReaderLeafIfc p)) fs = Vector::replicate(readAlias);
    let c <- mkLegacyReader(fs, p);
    assign u.a = x;
    assign y = u.o;
`elsif LEGACY_FIELD
    let c <- mkLegacyBoxReader(ReaderBox {callback: readAlias}, p);
    assign u.a = x;
    assign y = u.o;
`elsif CAPTURED
    let f = readPrefix(p);
    let unused = applyCount(f, 4);
    assign u.a = x;
    assign y = u.o;
`elsif LEGACY_CAPTURED
    let c <- mkApplyCount(readPrefix(p), 4);
    assign u.a = x;
    assign y = u.o;
`elsif CURRIED
    let f = applyCount(readPrefix(p));
    let unused = f(4);
    assign u.a = x;
    assign y = u.o;
`elsif UPDATED_VECTOR
    Vector#(2, function Bit#(8) read(Integer n)) fs = Vector::replicate(toByte);
    fs[1] = readPrefix(p);
    let unused = applyCount(fs[1], 4);
    assign u.a = x;
    assign y = u.o;
`elsif TUPLE_CALL
    let pair = tuple2(readAlias, p);
    let unused = tpl_1(pair)(forwardRef(p));
    assign u.a = x;
    assign y = u.o;
`elsif VECTOR_CALL
    Vector#(2, function Bit#(8) read(MkReaderLeafIfc p)) fs = Vector::replicate(readAlias);
    let unused = fs[x[0]](p);
    assign u.a = x;
    assign y = u.o;
`elsif FIELD_CALL
    ReaderBox box = ReaderBox {callback: readAlias};
    let unused = box.callback(p);
    assign u.a = x;
    assign y = u.o;
`elsif CASE
    let unused = readCase(p);
    assign u.a = x;
    assign y = u.o;
`elsif POLY
    Bit#(16) wide = readWide(p);
    assign u.a = x;
    assign y = truncate(wide);
`elsif LOOP
    assign u.a[3:0] = x[3:0];
    let unused = readPrefix(p, 5);
    assign u.a[7:4] = x[7:4];
    assign y = u.o;
`else
    // Mapping an empty vector and passing references do not read a port.
    Vector#(0,MkReaderLeafIfc) noLanes = Vector::replicate(p);
    let noReads = Vector::map(readAlias, noLanes);
    let emptyList = List::map(readAlias, List::nil);
    let noMatch = Vector::find(isZero, noLanes);
    let noCount = Vector::countIf(isZero, noLanes);
    let aliases = Vector::map(forwardRef, lanes);
    let skipped = readIf(False, p);
    let empty = readPrefix(p, 0);
    let f = readPrefix(p);
    let g = applyCount(f);
    Vector#(2, function Bit#(8) read(Integer n)) callbacks = Vector::replicate(toByte);
    callbacks[1] = f;
    let ordinary = applyCount(callbacks[0], 4);
    let none = applyCount(f, 0);
    assign u.a[3:0] = x[3:0];
    let low = f(4);
    let alsoLow = g(4);
    let legacyLow <- mkApplyCount(f, 4);
    assign u.a[7:4] = x[7:4];
    Bit#(16) wide = readWide(p);
    Vector#(2, function Bit#(8) read(MkReaderLeafIfc p)) fs = Vector::replicate(readAlias);
    let c <- mkCallReader(fs[0], p);
    let legacy <- mkLegacyReader(fs, p);
    let mapped = Vector::map(readAlias, aliases);
    Bit#(8) direct = mapped[1];
    if (x[0] == 0) direct = applyRead(readAlias, p);
    case (x[1])
        0: direct = p.a;
    endcase
    assign y = direct;
`endif
`endif
endmodule

endpackage
