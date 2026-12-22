package E12PortLib;

// Hand-written equivalent of what the compiler would generate for
// pure-port interface definitions (syntax.md 4.4), to validate the type-directed
// lowering across packages.

import Vector :: *;

typeclass PortIfc#(type ifc, type view, type outs, type wires)
   dependencies (ifc determines (view, outs, wires),
                 view determines (ifc, outs, wires),
                 outs determines (ifc, view, wires),
                 wires determines (ifc, view, outs));
   outs portOutInit;
   module mkPortWires(wires);
   function view portView(wires w);
   function ifc  portFinish(wires w, outs o);
endtypeclass

instance PortIfc#(Vector#(n, ifc), Vector#(n, view), Vector#(n, outs), Vector#(n, wires))
   provisos (PortIfc#(ifc, view, outs, wires));
   module mkPortWires(Vector#(n, wires));
      Vector#(n, wires) ws <- replicateM(mkPortWires);
      return ws;
   endmodule
   function Vector#(n, view) portView(Vector#(n, wires) ws) = map(portView, ws);
   function Vector#(n, ifc) portFinish(Vector#(n, wires) ws, Vector#(n, outs) os) =
      zipWith(portFinish, ws, os);
   portOutInit = replicate(portOutInit);
endinstance

// ---- interface StreamIn#(type t); output Bool ready; input Bool valid; input t x; endinterface
interface StreamIn#(type t);
   (* always_ready *)
   method Bool ready;
   (* always_ready, always_enabled, prefix = "" *)
   method Action valid((* port = "valid" *) Bool v);
   (* always_ready, always_enabled, prefix = "" *)
   method Action x((* port = "x" *) t v);
endinterface

typedef struct { Bool ready; Bool valid; t x; } StreamIn_View#(type t);
typedef struct { Bool ready; } StreamIn_Out#(type t);
interface StreamIn_Wires#(type t);
   interface Wire#(Bool) valid;
   interface Wire#(t) x;
endinterface

instance PortIfc#(StreamIn#(t), StreamIn_View#(t), StreamIn_Out#(t), StreamIn_Wires#(t))
   provisos (Bits#(t, st));
   module mkPortWires(StreamIn_Wires#(t));
      Wire#(Bool) vw <- mkBypassWire(reset_by noReset);
      Wire#(t) xw <- mkBypassWire(reset_by noReset);
      interface valid = vw;
      interface x = xw;
   endmodule
   function StreamIn_View#(t) portView(StreamIn_Wires#(t) w) =
      StreamIn_View { ready: ?, valid: w.valid._read, x: w.x._read };
   function StreamIn#(t) portFinish(StreamIn_Wires#(t) w, StreamIn_Out#(t) o) =
      (interface StreamIn;
          method ready = o.ready;
          method Action valid(Bool v); w.valid <= v; endmethod
          method Action x(t v); w.x <= v; endmethod
       endinterface);
   portOutInit = StreamIn_Out { ready: ? };
endinstance

// ---- interface StreamOut#(type t); input Bool ready; output Bool valid; output t x; endinterface
interface StreamOut#(type t);
   (* always_ready, always_enabled, prefix = "" *)
   method Action ready((* port = "ready" *) Bool v);
   (* always_ready *)
   method Bool valid;
   (* always_ready *)
   method t x;
endinterface

typedef struct { Bool ready; Bool valid; t x; } StreamOut_View#(type t);
typedef struct { Bool valid; t x; } StreamOut_Out#(type t);
interface StreamOut_Wires#(type t);
   interface Wire#(Bool) ready;
endinterface

instance PortIfc#(StreamOut#(t), StreamOut_View#(t), StreamOut_Out#(t), StreamOut_Wires#(t))
   provisos (Bits#(t, st));
   module mkPortWires(StreamOut_Wires#(t));
      Wire#(Bool) rw <- mkBypassWire(reset_by noReset);
      interface ready = rw;
   endmodule
   function StreamOut_View#(t) portView(StreamOut_Wires#(t) w) =
      StreamOut_View { ready: w.ready._read, valid: ?, x: ? };
   function StreamOut#(t) portFinish(StreamOut_Wires#(t) w, StreamOut_Out#(t) o) =
      (interface StreamOut;
          method Action ready(Bool v); w.ready <= v; endmethod
          method valid = o.valid;
          method x = o.x;
       endinterface);
   portOutInit = StreamOut_Out { valid: ?, x: ? };
endinstance

endpackage
