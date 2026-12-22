package PortProtocol;

import Vector::*;

export ByteIn(..), ByteOut, Link(..), LinkOut, Bus(..), Shell(..), readLow, readAt, readEdge;

interface ByteIn;
    input #(8) x;
endinterface

typedef Flipped#(ByteIn) ByteOut;

interface Link#(type t);
    output ready;
    input valid;
    input t x;
endinterface

typedef Flipped#(Link#(t)) LinkOut#(type t);

interface Bus;
    interface Vector#(2, Vector#(2, Link#(Bit#(8)))) dataIn;
    interface LinkOut#(Bit#(4)) control;
endinterface

interface Shell#(type t);
    interface t elem;
endinterface

// This helper is private. Calls from other packages still check only
// the bits used by readLow, even when its result is discarded.
function Bit#(4) low(ByteIn h);
    let p = h;
    return p.x[3:0];
endfunction
function Bit#(4) readLow(ByteIn p) = low(p);

Integer offset = 1;
function Integer indexOf(Integer i) = i + offset;
function Bit#(1) readAt(ByteIn p, Integer i) = p.x[indexOf(i)];

function Bit#(1) readEdge(Link#(Bit#(n)) p, Bool high);
    Integer msb = valueOf(n) - 1;
    let selected = high ? p.x[msb] : p.x[0];
    return selected;
endfunction

endpackage
