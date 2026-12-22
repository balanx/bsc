package NativeOrdering;

module mkMarker(output y);
    assign y = True;
endmodule

// A neighbouring port instance must not affect legacy constant folding,
// or force evaluation of a branch rejected as a dynamic module.
module mkOrderCheck#(Bool beforeMarker, Bool afterMarker)(Empty);
    Reg#(Bit#(4)) r <- mkReg(0);
    if (beforeMarker) begin
        let u <- mkMarker;
    end
    Bit#(8) a = {r,4'b0011};
    Bit#(12) b = {r,a};
`ifdef DYNAMIC
    if (r == 1) begin
        Reg#(Bool) q <- message("visited rejected branch", error("unexpected effect"));
`else
    if (b[0] == 1) begin
        Reg#(Bool) q <- mkReg(True);
`endif
    end
    if (afterMarker) begin
        let u <- mkMarker;
    end
endmodule

module mkBeforeMarker(Empty);
    let m <- mkOrderCheck(True,False);
endmodule
module mkAfterMarker(Empty);
    let m <- mkOrderCheck(False,True);
endmodule
module mkNoMarker(Empty);
    let m <- mkOrderCheck(False,False);
endmodule

endpackage
