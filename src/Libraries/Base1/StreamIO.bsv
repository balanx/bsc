package StreamIO;

export StreamIn(..), StreamOut;

// The producer holds valid and x until both valid and ready are asserted.
interface StreamIn#(type t);
    output Bool ready;
    input  Bool valid;
    input  t x;
endinterface

typedef Flipped#(StreamIn#(t)) StreamOut#(type t);

endpackage
