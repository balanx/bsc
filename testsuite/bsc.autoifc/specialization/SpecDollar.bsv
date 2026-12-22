package SpecDollar;

module mkA$B(output #(8) y);
    assign y = 1;
endmodule

module mkA_B(output #(8) y);
    assign y = 2;
endmodule

module mkDollars(output #(8) y);
    let a <- mkA$B;
`ifdef CLASH
    let b <- mkA_B;
    assign y = a.y + b.y;
`else
    assign y = a.y;
`endif
endmodule

endpackage
