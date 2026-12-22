package E18b;

interface Sub18;
   (* always_ready *) method Bool ready;
endinterface

// root port "si_ready" and subinterface si's port "ready" both flatten to si_ready
interface Ifc18b;
   (* always_ready *) method Bool si_ready;
   interface Sub18 si;
endinterface

(* synthesize *)
module mkPortClash(Ifc18b);
   return (interface Ifc18b;
              method si_ready = True;
              interface Sub18 si; method ready = False; endinterface
           endinterface);
endmodule

endpackage
