// no_default_reset (syntax.md 6.1): a register without an initial value
// needs no reset; an initial value is rejected where it is written.
package ClockNoReset;

(* no_default_reset *)
module mkNoResetRegs (input #(8) a output reg #(8) cnt
`ifdef OUT_INIT
    = 0
`endif
    );
    reg #(8) r
`ifdef BODY_INIT
        = 3
`endif
        ;
    rule step; cnt <= cnt + a; r <= cnt; endrule
endmodule

endpackage
