package SpecDiag;

// Errors inside a specialization name its key and the instance that
// requested it, not the internal name of the module.
module #(numeric w) mkWide(input #(w) a output #(w) s);
    if (valueOf(w) > 8) error("too wide");
    assign s = a + 1;
endmodule

module mkDiag(input #(16) x output #(16) y);
    let narrow <- mkWide#(8);
    let wide <- mkWide#(16);
    assign narrow.a = x[7:0];
    assign wide.a = x;
    assign y = wide.s + zeroExtend(narrow.s);
endmodule

endpackage
