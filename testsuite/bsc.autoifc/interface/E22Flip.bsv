package E22Flip;

// Flipped via associated type functions (ATF, already in this repository)
typeclass Flip#(type a, type b)
   dependencies (a determines b, b determines a);
   type Flipped#(type a) = b;
endtypeclass

// what the compiler would generate for "interface SIn#(type t); output Bool ready; input Bool valid; endinterface"
interface SIn#(type t);
   (* always_ready *)
   method Bool ready;
   (* always_ready, always_enabled, prefix = "" *)
   method Action valid((* port = "valid" *) Bool v);
endinterface

// ... and for its flipped form
interface SOut#(type t);
   (* always_ready, always_enabled, prefix = "" *)
   method Action ready((* port = "ready" *) Bool v);
   (* always_ready *)
   method Bool valid;
endinterface

instance Flip#(SIn#(t), SOut#(t));
endinstance
instance Flip#(SOut#(t), SIn#(t));
endinstance

// a library could define the opposite direction as a synonym of the flipped type
typedef Flipped#(SIn#(t)) SOut2#(type t);

interface Top22;
   interface SIn#(Bit#(8))           a;
   interface Flipped#(SIn#(Bit#(8))) b;    // = SOut#(Bit#(8))
   interface SOut2#(Bit#(8))         c;    // = SOut#(Bit#(8))
   interface Flipped#(Flipped#(SIn#(Bit#(8)))) d;   // = SIn#(Bit#(8))
endinterface

(* synthesize *)
module mkFlip(Top22);
   Wire#(Bool) av <- mkBypassWire;
   Wire#(Bool) br <- mkBypassWire;
   Wire#(Bool) cr <- mkBypassWire;
   Wire#(Bool) dv <- mkBypassWire;
   interface SIn a;
      method ready = br;
      method Action valid(Bool v); av <= v; endmethod
   endinterface
   interface SOut b;
      method Action ready(Bool v); br <= v; endmethod
      method valid = av;
   endinterface
   interface SOut c;
      method Action ready(Bool v); cr <= v; endmethod
      method valid = dv;
   endinterface
   interface SIn d;
      method ready = cr;
      method Action valid(Bool v); dv <= v; endmethod
   endinterface
endmodule

endpackage
