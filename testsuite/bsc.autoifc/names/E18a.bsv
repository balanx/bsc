package E18a;

interface Ifc18a;
   (* always_ready *) method Bit#(8) r;
endinterface

// internal register renamed with inst_name = "r_reg", while the user
// also declares an instance named r_reg
(* synthesize *)
module mkInstName(Ifc18a);
   (* inst_name = "r_reg" *) Reg#(Bit#(8)) r <- mkReg(0);
   Reg#(Bit#(8)) r_reg <- mkReg(1);
   rule tick; r <= r + r_reg; r_reg <= r_reg + 1; endrule
   return (interface Ifc18a; method r = r; endinterface);
endmodule

endpackage
