package E13c;

import E12PortLib :: *;

interface Ifc13c;
   interface StreamIn#(Bit#(8)) si;
endinterface

// (c) "si.valid = True;" attempts to drive an input of si
(* synthesize *)
module mkE13c(Ifc13c);
   StreamIn_Wires#(Bit#(8)) si_w <- mkPortWires;
   StreamIn_View#(Bit#(8))  si = portView(si_w);
   StreamIn_Out#(Bit#(8))   si_out = portOutInit;

   si_out.valid = True;     si.valid = si_out.valid;
   si_out.ready = True;     si.ready = si_out.ready;

   return (interface Ifc13c;
              interface si = portFinish(si_w, si_out);
           endinterface);
endmodule

endpackage
