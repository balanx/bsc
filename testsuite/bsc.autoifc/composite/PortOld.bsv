package PortOld;

import Vector::*;

// No import of a composite declaration. The result type becomes known
// only after substituting the caller's actual type.
typedef t Alias#(type t);

interface Holder#(type t);
    method Bool active;
    interface t nested;
endinterface

module mkLegacy#(t arg)(Alias#(t));
    return arg;
endmodule
module mkLegacyVec#(Vector#(2,t) arg)(Vector#(2,t));
    return arg;
endmodule
module mkLegacyMix#(t arg)(Holder#(t));
    method active = True;
    interface nested = arg;
endmodule

interface OldRead#(type t);
    method t value;
endinterface

module mkLegacyRead#(t arg)(OldRead#(t));
    method value = arg;
endmodule

// The receiver has no type parameters. The result is fixed per call.
interface OldPoly;
    method t identity(t arg);
endinterface

module mkOldPoly(OldPoly);
    method identity(arg) = arg;
endmodule

function t relay(OldPoly p, t arg) = p.identity(arg);

endpackage
