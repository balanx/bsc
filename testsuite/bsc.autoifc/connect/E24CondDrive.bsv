package E24CondDrive;

import E0Add :: *;

interface Ifc24;
   (* always_ready *) method Bit#(8) o;
endinterface

// an always_enabled input of an instance driven from a rule that does not fire every cycle
(* synthesize *)
module mkCondDrive(Ifc24);
   Reg#(Bit#(8)) cnt <- mkReg(0);
   AddIfc u <- mkAdd;
   rule tick; cnt <= cnt + 1; endrule
   rule drive_a (cnt[0] == 1); u.a(1); endrule
   (* fire_when_enabled, no_implicit_conditions *) rule drive_b; u.b(2); endrule
   method o = u.sum;
endmodule

endpackage
