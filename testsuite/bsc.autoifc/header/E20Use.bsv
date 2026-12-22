package E20Use;

import E20Lib :: *;

interface Ifc20;
   (* always_ready *) method Bit#(8) o;
endinterface

// uses the instance's fields; E20Lib without -D: T0010 missing export,
// -D EXPORT_IFC: T0139 abstract type, -D EXPORT_IFC_FIELDS: T0035 (phantom n not inferable)
(* synthesize *)
module mkUse20(Ifc20);
   let u <- mkAdd2;
   (* fire_when_enabled, no_implicit_conditions *) rule c; u.a(1); endrule
   return (interface Ifc20; method o = u.sum; endinterface);
endmodule

endpackage
