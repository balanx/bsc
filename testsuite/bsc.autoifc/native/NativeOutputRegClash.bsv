package NativeOutputRegClash;

// Both inputs would become the targets of assignments to the register's
// internal wires. Report both names before writing the Verilog.
module mkRegClashPorts(input cnt$EN input #(8) cnt$D_IN output reg #(8) cnt = 0);
    rule tick (!cnt$EN);
        cnt <= cnt$D_IN + 1;
    endrule
endmodule

// Compare flattened names too, including those of composite fields.
interface Control;
    input cnt$EN;
endinterface
module mkRegClashField(interface Control ctrl input #(8) x output reg #(8) ctrl_cnt = 0);
    rule tick (!ctrl.cnt$EN);
        ctrl_cnt <= x;
    endrule
endmodule

// The storage instance has its own signal names before the final rename.
module mkRegClashStorage(input cnt_reg$EN input #(8) x output reg #(8) cnt = 0);
    rule tick (!cnt_reg$EN);
        cnt <= x;
    endrule
endmodule

// Only exact matches conflict. Dollar removal handles distinct identifiers.
module mkRegNamesOK(input cnt$EN_next input #(8) cnt_D_IN output reg #(8) cnt = 0);
    rule tick (cnt$EN_next);
        cnt <= cnt_D_IN + 1;
    endrule
endmodule

endpackage
