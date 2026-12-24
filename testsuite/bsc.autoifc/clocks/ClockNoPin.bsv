// A native module with no_default_clock has no CLK pin (syntax.md 6.1).
// Its ports keep the clock of the module that instantiates it.
package ClockNoPin;

(* no_default_clock, no_default_reset *)
module mkNoPinAdd (input #(8) a, b output #(8) sum);
    assign sum = a + b;
endmodule

// A clocked module connects no CLK to it.
module mkNoPinTop (input #(8) x output #(8) z);
    let u <- mkNoPinAdd;
    assign u.a = x;
    assign u.b = 1;
    assign z = u.sum;
endmodule

// A module without the pin can instantiate one too.
(* no_default_clock, no_default_reset *)
module mkNoPinChain (input #(8) x output #(8) z);
    let u <- mkNoPinAdd;
    let v <- mkNoPinAdd;
    assign u.a = x;
    assign u.b = x;
    assign v.a = u.sum;
    assign v.b = 3;
    assign z = v.sum;
endmodule

// State on a clock parameter does not need the default clock.
(* no_default_clock, no_default_reset *)
module (Clock c2, Reset r2) mkNoPinMixed (input #(8) a output #(8) y);
    Reg#(Bit#(8)) slow <- mkReg(0, clocked_by c2, reset_by r2);
    rule tock; slow <= slow + 1; endrule
    assign y = a;
endmodule

// Each specialization has no pin either.
(* no_default_clock, no_default_reset *)
module #(numeric w) mkNoPinWidth (input #(w) a, b output #(w) s);
    assign s = a + b;
endmodule

module mkNoPinWidths (input #(8) x output #(8) z output #(16) zz);
    let u <- mkNoPinWidth#(8);
    let v <- mkNoPinWidth#(16);
    assign u.a = x;
    assign u.b = x;
    assign v.a = zeroExtend(x);
    assign v.b = 16'h100;
    assign z = u.s;
    assign zz = v.s;
endmodule

// Without no_default_reset the reset pin stays.
(* no_default_clock *)
module mkNoPinReset (input #(8) a output #(8) y);
    assign y = a;
endmodule

// As a Bluesim top, the simulation drives its clock (it has no pin).
(* no_default_clock, no_default_reset *)
module mkNoPinConst (output #(8) y);
    assign y = 5;
endmodule

// Simulated with Bluesim and Verilog: a legacy testbench drives it.
(* synthesize *)
module mkNoPinRun ();
    Reg#(Bit#(8)) c <- mkReg(0);
    let u <- mkNoPinAdd;
    let v <- mkNoPinChain;
    assign u.a = c;
    assign u.b = 100;
    assign v.x = c;
    rule step;
        $display("c=%0d sum=%0d chain=%0d", c, u.sum, v.z);
        c <= c + 1;
        if (c == 3) $finish(0);
    endrule
endmodule

endpackage
