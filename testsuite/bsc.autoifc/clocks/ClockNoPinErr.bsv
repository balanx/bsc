// Without the CLK pin nothing may need the default clock: G0149 names it.
package ClockNoPinErr;

(* no_default_clock *)
module mkNoPinOutReg (output reg #(8) cnt = 0);
    rule r; cnt <= cnt + 1; endrule
endmodule

(* no_default_clock *)
module mkNoPinReg (input #(8) a output #(8) y);
    reg #(8) r = 0;
    rule step; r <= a; endrule
    assign y = r;
endmodule

(* no_default_clock *)
module mkNoPinTask (input #(8) a output #(8) y);
    rule show; $display("a=%d", a); endrule
    assign y = a;
endmodule

module mkNoPinCounter (output reg #(8) n = 0);
    rule r; n <= n + 1; endrule
endmodule

(* no_default_clock *)
module mkNoPinChild (output #(8) y);
    let u <- mkNoPinCounter;
    assign y = u.n;
endmodule

endpackage
