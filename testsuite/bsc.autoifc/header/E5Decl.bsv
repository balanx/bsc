package E5Decl;

module mkTest(Empty);
endmodule

// Is "mkTest u4;" parsed as a declaration of u4 with type variable mkTest?
module mkUse(Empty);
   mkTest u4;
endmodule

endpackage
