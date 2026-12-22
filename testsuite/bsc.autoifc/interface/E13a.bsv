package E13a;

import E12PortLib :: *;

interface Ifc13a;
   interface StreamIn#(Bit#(8))  si;
   interface StreamOut#(Bit#(8)) so;
endinterface

// (a) so.valid never assigned: out-struct default = warning + 0
(* synthesize *)
module mkE13a(Ifc13a);
   StreamIn_Wires#(Bit#(8))  si_w <- mkPortWires;
   StreamIn_View#(Bit#(8))   si = portView(si_w);
   si.ready = error("si.ready is read before it is assigned");
   StreamIn_Out#(Bit#(8))    si_out = StreamIn_Out { ready: warning("output si.ready is not assigned, tied to 0", False) };
   StreamOut_Wires#(Bit#(8)) so_w <- mkPortWires;
   StreamOut_View#(Bit#(8))  so = portView(so_w);
   so.valid = error("so.valid is read before it is assigned");
   so.x     = error("so.x is read before it is assigned");
   StreamOut_Out#(Bit#(8))   so_out = StreamOut_Out { valid: warning("output so.valid is not assigned, tied to 0", False),
                                                      x:     warning("output so.x is not assigned, tied to 0", 0) };

   so_out.x = si.x;          so.x = so_out.x;
   si_out.ready = so.ready;  si.ready = si_out.ready;

   return (interface Ifc13a;
              interface si = portFinish(si_w, si_out);
              interface so = portFinish(so_w, so_out);
           endinterface);
endmodule

endpackage
