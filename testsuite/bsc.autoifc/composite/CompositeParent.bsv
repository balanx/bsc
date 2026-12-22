package CompositeParent;

// Keep PortProtocol transitive. Protocol fields remain accessible
// through the type of an instance in both kinds of parent.
import PortChildren::*;

interface Parent;
    (* always_ready *) method Bit#(8) answer;
endinterface

(* no_default_reset *)
module mkOldParent(Parent);
    let u <- mkTake;
    assign u.d.x = 42;
    method answer = u.y;
endmodule

module mkParent(input en input valid input #(8) x output ready);
    let u <- mkBridge;
    assign u.en = en;
    assign u.load = True;
    assign u.d = x;
    assign u.si.valid = valid;
    assign u.si.x = x;
    assign ready = u.si.ready;
endmodule

endpackage
