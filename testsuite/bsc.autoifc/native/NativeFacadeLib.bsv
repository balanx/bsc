package NativeFacadeLib;

// No export list: the generated interfaces MkFooIfc and MkBarIfc are
// exported with everything else.
module mkFoo (input #(8) a output #(8) y);
    assign y = a + 1;
endmodule

module #(numeric w) mkBar (input #(w) a output #(w) y);
    assign y = a;
endmodule

module mkBar8 = mkBar#(8);

endpackage
