package E17d;

interface SelIfc;
   (* always_ready, always_enabled, prefix = "" *)
   method Action a((* port = "a" *) Bit#(8) v);
   (* always_ready, always_enabled, prefix = "" *)
   method Action sel((* port = "sel" *) Bool v);
   (* always_ready *)
   method Bit#(8) o;
endinterface

// o = sel ? a : 5
(* synthesize *)
module mkSel(SelIfc);
   Wire#(Bit#(8)) a_w <- mkBypassWire;
   Wire#(Bool)    s_w <- mkBypassWire;
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method Action sel(Bool v); s_w <= v; endmethod
   method o = s_w ? a_w : 5;
endmodule

interface OIfc17d;
   (* always_ready *) method Bit#(8) q;
endinterface

// a = sel ? 3 : o + 1 : structurally a -> o -> a, but never active at the same time
(* synthesize *)
module mkFalseLoop(OIfc17d);
   Reg#(Bool) s <- mkReg(False);
   SelIfc u <- mkSel;
   (* fire_when_enabled, no_implicit_conditions *) rule c1; u.sel(s); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule c2; u.a(s ? 3 : u.o + 1); endrule
   rule t; s <= !s; endrule
   method q = u.o;
endmodule

endpackage
