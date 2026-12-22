package E18c;

import E12PortLib :: *;
import E12Use :: *;

interface Ifc18c;
   (* always_ready *) method Bool r;
endinterface

// parent-side signal names of an instance's subinterface ports
(* synthesize *)
module mkPassParent(Ifc18c);
   MkPassIfc u <- mkPass;
   (* fire_when_enabled, no_implicit_conditions *) rule c1; u.si.valid(True); u.si.x(1); u.so.ready(True); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c2;
      for (Integer i = 0; i < 2; i = i + 1) begin u.ci[i].valid(False); u.ci[i].x(0); u.co[i].ready(True); end
   endrule
   return (interface Ifc18c; method r = u.si.ready && u.co[1].valid; endinterface);
endmodule

endpackage
