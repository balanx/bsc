package E12Use;

// A module in another package whose header would be:
//   module mkPass (interface StreamIn#(Bit#(8)) si  interface StreamOut#(Bit#(8)) so
//                  interface Vector#(2, StreamIn#(Bit#(8)))  ci
//                  interface Vector#(2, StreamOut#(Bit#(8))) co);
// This baseline uses PortIfc instances from E12PortLib to model port groups.
// The native frontend obtains field directions from the interface declarations.
//   - The output struct fields are plain values here. E15Dup separately
//     models the checks for duplicate and missing assignments.
//   - StreamOut is written out separately in E12PortLib; the library will define
//     it as "typedef Flipped#(StreamIn#(t)) StreamOut#(type t);" (see E22Flip)

import Vector :: *;
import E12PortLib :: *;

interface MkPassIfc;
   interface StreamIn#(Bit#(8))  si;
   interface StreamOut#(Bit#(8)) so;
   interface Vector#(2, StreamIn#(Bit#(8)))  ci;
   interface Vector#(2, StreamOut#(Bit#(8))) co;
endinterface

(* synthesize *)
module mkPass(MkPassIfc);
   // ---- generated prologue (one block per port group)
   StreamIn_Wires#(Bit#(8))  si_w <- mkPortWires;
   StreamIn_View#(Bit#(8))   si     = portView(si_w);
   StreamIn_Out#(Bit#(8))    si_out = portOutInit;
   StreamOut_Wires#(Bit#(8)) so_w <- mkPortWires;
   StreamOut_View#(Bit#(8))  so     = portView(so_w);
   StreamOut_Out#(Bit#(8))   so_out = portOutInit;
   Vector#(2, StreamIn_Wires#(Bit#(8)))  ci_w <- mkPortWires;
   Vector#(2, StreamIn_View#(Bit#(8)))   ci     = portView(ci_w);
   Vector#(2, StreamIn_Out#(Bit#(8)))    ci_out = portOutInit;
   Vector#(2, StreamOut_Wires#(Bit#(8))) co_w <- mkPortWires;
   Vector#(2, StreamOut_View#(Bit#(8)))  co     = portView(co_w);
   Vector#(2, StreamOut_Out#(Bit#(8)))   co_out = portOutInit;

   // ---- native port assignments modeled by the local structs below
   // so.x = si.x + 1;  so.valid = si.valid;  si.ready = so.ready;
   // Without the "+ 1", the three assignments are equivalent to "so <> si;".
   so_out.x = si.x + 1;          so.x = so_out.x;
   so_out.valid = si.valid;      so.valid = so_out.valid;
   si_out.ready = so.ready;      si.ready = si_out.ready;
   // for (...) begin co[i].x = ci[i].x; co[i].valid = ci[i].valid; ci[i].ready = co[i].ready; end
   // The loop is equivalent to "for (...) co[i] <> ci[i];" or "co <> ci;".
   for (Integer i = 0; i < 2; i = i + 1) begin
      co_out[i].x = ci[i].x;          co[i].x = co_out[i].x;
      co_out[i].valid = ci[i].valid;  co[i].valid = co_out[i].valid;
      ci_out[i].ready = co[i].ready;  ci[i].ready = ci_out[i].ready;
   end

   // ---- generated epilogue
   // (the compiler builds the Cinterface directly; in source we must use
   //  "return interface ..." because "interface si = ..." clashes with variable si)
   return (interface MkPassIfc;
              interface si = portFinish(si_w, si_out);
              interface so = portFinish(so_w, so_out);
              interface ci = portFinish(ci_w, ci_out);
              interface co = portFinish(co_w, co_out);
           endinterface);
endmodule

endpackage
