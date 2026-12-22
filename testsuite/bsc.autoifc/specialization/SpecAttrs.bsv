package SpecAttrs;

(* synthesize *)
module mkIgnored(output #(8) y);
    assign y = 0;
endmodule

module mkUnused(output #(8) y);
    assign y = 1;
endmodule

endpackage
