package CondClock;

// noClock is part of the key. The module has no port for the clock.
module (Clock c2) mkCdc (
    input #(8) d
    if (c2 != noClock)
        output #(8) q2
    output #(8) q
);
    assign q = d;
    if (c2 != noClock) assign q2 = d + 1;
endmodule

module (Clock c3) mkCdcTop (input #(8) x output #(8) y1, y2, y3);
    let a <- mkCdc(c3);
    let b <- mkCdc(noClock);
    assign a.d = x;
    assign b.d = x;
    assign y1 = a.q;
    assign y2 = a.q2;
    assign y3 = b.q;
endmodule

endpackage
