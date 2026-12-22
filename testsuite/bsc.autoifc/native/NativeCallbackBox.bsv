package NativeCallbackBox;

// This package sees only data and functions. A caller in another package
// can supply a reader that has already captured its interface.
typedef function Bit#(1) read(Integer i) Reader;
typedef struct { Reader get; } Box;

function Bit#(1) applyBox(Box b, Integer i) = b.get(i);

function Bit#(1) unpackBox(Box b, Integer i);
    match Box {get: .f} = b;
    return f(i);
endfunction

function Reader wrap(Box b);
    function Bit#(1) again(Integer i) = b.get(i);
    return again;
endfunction

// An ordinary interface method can take a computed index whose width
// is only resolved during regular type checking.
interface Indexed#(numeric type n);
    method Bit#(1) at(Bit#(n) index);
endinterface

module mkLegacyIndex#(Indexed#(n) mem, Bit#(n) first, Bit#(n) size, Box b)(Empty);
    let last = first + (size - 1);
    let unused = mem.at(last) & b.get(0);
endmodule

endpackage
