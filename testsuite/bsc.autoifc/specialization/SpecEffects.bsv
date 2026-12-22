package SpecEffects;

module (Integer n) mkLog(input #(8) x output #(8) y);
    Handle h <- openFile("children.txt", AppendMode);
    hPutStrLn(h, integerToString(n));
    hClose(h);
    assign y = x + fromInteger(n);
endmodule

module mkEffects(input #(8) x output #(8) y);
    Handle parent <- openFile("parent.txt", WriteMode);
    hPutStrLn(parent, "before");
    let a <- mkLog(3);
    let b <- mkLog(1 + 2);
    let c <- mkLog(4);
    assign a.x = x;
    assign b.x = a.y;
    assign c.x = b.y;
    assign y = c.y;
    hPutStrLn(parent, "after");
    hClose(parent);
endmodule

endpackage
