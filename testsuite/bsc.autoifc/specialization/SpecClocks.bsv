package SpecClocks;

// Instances with different clocks and resets share one specialization.
module (Clock c2, Integer n, Reset r2) mkClocked(output reg #(8) count = 0);
    rule tick;
        count <= count + 1;
    endrule
    Reg#(Bit#(8)) r <- mkReg(fromInteger(n), clocked_by c2, reset_by r2);
    rule shadow;
        r <= r + 1;
    endrule
endmodule

module (Integer k) mkChosen(output #(8) y);
    assign y = fromInteger(k);
endmodule

interface Domains;
    (* always_ready *) method Bit#(8) result;
endinterface

// The ports of a native module are in its default clock domain.
module mkDomains#(Clock c2, Reset r2, Clock c3, Reset r3)(Domains);
    Clock c <- exposeCurrentClock;
    let u <- mkClocked(c2, 5, r2);
    let v <- mkClocked(c3, 5, r3);
    let i <- mkChosen(clockOf(u.count) == c ? 3 : 1);
    let j <- mkChosen(clockOf(v.count) == c ? 9 : 7);
    method result = i.y + j.y + u.count + v.count;
endmodule

endpackage
