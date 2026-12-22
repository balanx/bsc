package E14Let;

interface OIfc14;
   (* always_ready *) method Bit#(8) o1;
   (* always_ready *) method Bit#(8) o2;
endinterface

// existing BSV: "let" inside a for block vs plain assignment to an outer variable
(* synthesize *)
module mkLet(OIfc14);
   Bit#(8) s1 = 0;
   Bit#(8) s2 = 0;
   for (Integer i = 0; i < 1; i = i + 1) begin
      let s1 = 5;      // new binding, local to the block
      s2 = 7;          // assignment to the outer variable
   end
   return (interface OIfc14;
              method o1 = s1;
              method o2 = s2;
           endinterface);
endmodule

endpackage
