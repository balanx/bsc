package E14bLet;

// existing BSV: "let" of a name already declared in the same scope
module mkLetB(Empty);
   Bit#(8) s = 0;
   let s = 1;
endmodule

endpackage
