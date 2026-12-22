package SpecRoots;

// Native roots are elaborated in the order of -g. mkB is defined before
// mkA, so the order of -g is not the order of the definitions.
module #(numeric w) mkLeaf(input #(w) x output #(w) y);
    messageM("leaf");
`ifdef BAD_LEAF
    error("bad leaf");
`endif
    assign y = x;
endmodule

module mkB(input #(8) x output #(8) y);
    messageM("root B");
`ifdef ERRORS
    error("error in B");
`endif
    let u <- mkLeaf#(8);
    assign u.x = x; assign y = u.y;
endmodule

module mkA(input #(8) x output #(8) y);
    messageM("root A");
`ifdef ERRORS
    error("error in A");
`endif
    let u <- mkLeaf#(8);
    assign u.x = x; assign y = u.y;
endmodule

module mkOk(input #(8) x output #(8) y);
    assign y = x;
endmodule

endpackage
