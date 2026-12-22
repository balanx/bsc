package E20Lib;

// explicit export list names the module; its interface type is exported
// only when EXPORT_IFC (abstract) or EXPORT_IFC_FIELDS (with fields) is defined
export mkAdd2;
`ifdef EXPORT_IFC
export MkAdd2Ifc;
`endif
`ifdef EXPORT_IFC_FIELDS
export MkAdd2Ifc(..);
`endif

interface MkAdd2Ifc#(numeric type n);   // n is not used by any field
   (* always_ready, always_enabled, prefix = "" *)
   method Action a((* port = "a" *) Bit#(8) v);
   (* always_ready *)
   method Bit#(8) sum;
endinterface

module mkAdd2(MkAdd2Ifc#(n));
   Wire#(Bit#(8)) a_w <- mkBypassWire;
   method Action a(Bit#(8) v); a_w <= v; endmethod
   method sum = a_w + fromInteger(valueOf(n));
endmodule

endpackage
