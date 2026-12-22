package E20bUse;

import E20Lib :: *;

interface Ifc20b;
   (* always_ready *) method Bit#(8) o;
endinterface

// compile E20Lib with -D EXPORT_IFC_FIELDS; the phantom type parameter n
// cannot be inferred from the connections, so it is given by an annotation
(* synthesize *)
module mkUse20b(Ifc20b);
   MkAdd2Ifc#(3) u <- mkAdd2;   // phantom n given by annotation
   (* fire_when_enabled, no_implicit_conditions *) rule c; u.a(1); endrule
   return (interface Ifc20b; method o = u.sum; endinterface);
endmodule

endpackage
