package P;

module (String tag) mkTag(input #(8) x output #(8) y);
    assign y = x + ((tag == "333") ? 3 : 5);
endmodule

module #(numeric w) (Integer d) mkOffset(input #(w) x output #(w) y);
    assign y = x + fromInteger(d);
endmodule

module mkStage(input #(8) x output #(8) y);
    let a <- mkOffset#(TAdd#(4,4))(1+2);
    assign a.x = x;
    assign y = genPackageName == "P" ? a.y : 0;
endmodule

endpackage
