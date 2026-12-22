package E23c;

import Vector :: *;

// Hand-written equivalent of what the compiler would generate for
//   module #(numeric w  type t  numeric n) (Integer depth) mkExample (
//       output #(w) a
//       output t    tag
//   );
// n is used only in the body, so it appears only as an interface type parameter
interface MkExampleIfc#(numeric type w, type t, numeric type n);
   (* always_ready *) method Bit#(w) a;
   (* always_ready *) method t tag;
endinterface

module mkExample#(Integer depth)(MkExampleIfc#(w, t, n))
   provisos (Bits#(t, st), Literal#(t));
   Reg#(Bit#(w)) r <- mkReg(fromInteger(depth + valueOf(n)));
   method a = r;
   method tag = 0;
endmodule

// "mkExample#(T1, T2, T3)(args)" lowers to a call of one generic helper whose
// proxy carries the whole generated interface type, so the parser does not
// need the kinds of the type actuals; the type checker infers them from the
// interface definition. The helper would live in Prelude; it cannot be called
// asIfc, which Prelude already defines with one argument.
function m#(i) withIfcType(StarArg#(i) p, m#(i) x) provisos (IsModule#(m, c)) = x;

typedef 16 W16;

interface Ifc23c;
   (* always_ready *) method Bit#(16) a;
   (* always_ready *) method Bit#(4) b;
endinterface

(* synthesize *)
module mkIfcProxy(Ifc23c);
   // mkExample#(W16, UInt#(8), 5)(4): a numeric typedef alias, and n = 5 used only in the body
   let u <- withIfcType(StarArg#(MkExampleIfc#(W16, UInt#(8), 5))'(?), mkExample(4));
   // mkExample#(4, UInt#(2), 0)(1) passed as an argument to replicateM
   Vector#(2, MkExampleIfc#(4, UInt#(2), 0)) vs <-
      replicateM(withIfcType(StarArg#(MkExampleIfc#(4, UInt#(2), 0))'(?), mkExample(1)));
   method a = u.a;
   method b = vs[1].a;
endmodule

endpackage
