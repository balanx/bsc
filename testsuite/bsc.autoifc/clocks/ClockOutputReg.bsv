package ClockOutputReg;

// output reg uses the default clock and reset of its module (syntax.md 5.1).
// With an initial value it resets synchronously; without one it does not.
module mkCount(input #(1) en output reg #(8) cnt = 0, output reg #(8) raw);
    rule tick (en == 1);
        cnt <= cnt + 1;
        raw <= cnt;
    endrule
endmodule

// Other clock and reset arguments do not apply to output registers.
module (Clock c2, Reset r2) mkTwo(output reg #(8) q = 5);
    rule tick; q <= q + 1; endrule
endmodule

// The parent chooses the reset of the instance.
module (Reset r2) mkParent(output #(8) y);
    let u <- mkCount(reset_by r2);
    assign u.en = 1;
    assign y = u.cnt;
endmodule

module mkNoReset(output #(8) y);
    let u <- mkCount(reset_by noReset);
    assign u.en = 1;
    assign y = u.cnt;
endmodule

// An asynchronous reset: an internal register behind a plain output.
module mkAsync(input #(8) x output #(8) y);
    Reg#(Bit#(8)) r <- mkRegA(0);
    rule tick; r <= x; endrule
    assign y = r;
endmodule

endpackage
