package NativeFinal;

// A read sees the final drivers of a port, in any statement order.
// Only a value needed during elaboration must be driven before its use.

module mkFinalLeaf(input #(8) a output #(8) y);
    assign y = a + 1;
endmodule

`ifdef CYCLE
module mkFinal(input #(8) x output #(8) y, z);
    assign y = z + 1;
    assign z = y;
endmodule
`elsif CYCLE_BITS
module mkFinal(input #(8) x output #(8) y, z);
    assign y[0] = y[1];
    assign y[1] = y[0];
    assign y[7:2] = 0;
    assign z = x;
endmodule
`elsif STATIC_LATE
module mkFinal(input #(8) x output #(8) y, z);
    if (z == 5) assign y = x; else assign y = 0;
    assign z = 5;
endmodule
`elsif EQ_OWN
module mkFinal(input #(8) x output #(8) y, z);
    y = x;
    assign z = x;
endmodule
`elsif EQ_INST
module mkFinal(input #(8) x output #(8) y, z);
    let u <- mkFinalLeaf;
    u.a = x;
    assign y = u.y;
    assign z = x;
endmodule
`elsif WRITE_INST
module mkFinal(input #(8) x output #(8) y, z);
    let u <- mkFinalLeaf;
    rule drive; u.a <= x; endrule
    assign y = u.y;
    assign z = x;
endmodule
`elsif ASSIGN_VAR
module mkFinal(input #(8) x output #(8) y, z);
    Bit#(8) v = 0;
    assign v = x;
    assign y = v;
    assign z = x;
endmodule
`elsif ASSIGN_RULE
module mkFinal(input #(8) x output #(8) y, z);
    rule r; assign y = x; endrule
    assign z = x;
endmodule
`elsif ASSIGN_INPUT
module mkFinal(input #(8) x output #(8) y, z);
    assign x = 1;
    assign y = x;
    assign z = x;
endmodule
`else
// The output y is read before it is driven.
module mkFinal(input #(8) x output #(8) y, z);
    assign z = y + 1;
    assign y = x;
endmodule

// The instance input is read before it is driven.
module mkFinalInstance(input #(8) x output #(8) y);
    let u <- mkFinalLeaf;
    assign y = u.a + u.y;
    assign u.a = x;
endmodule

// Different bits of one port do not form a cycle.
module mkFinalBits(output #(8) y);
    assign y[7:4] = y[3:0] + 1;
    assign y[3:0] = 4;
endmodule

// An elaboration-time use after the driver folds the condition.
module mkFinalStatic(input #(8) x output #(8) y, z);
    assign z = 5;
    if (z == 5) assign y = x; else assign y = 0;
endmodule

// A legacy parent drives the instance with 'assign' as well.
interface Value;
    method Bit#(8) value;
endinterface

module mkFinalLegacy(Value);
    Reg#(Bit#(8)) r <- mkReg(0);
    let u <- mkFinalLeaf;
    assign u.a = r;
    rule tick; r <= u.y; endrule
    method value = u.y;
endmodule
`endif

endpackage
