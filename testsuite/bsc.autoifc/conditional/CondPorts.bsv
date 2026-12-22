package CondPorts;

import StreamIO::*;

// A port exists when the condition on the module parameters holds.
module (Integer lanes, Bool hasEn) mkFoo (
    input #(8) a
    if (hasEn)
        input en
    if (lanes != 0) begin
        interface StreamIn#(Bit#(8)) si
        output busy
    end
    output #(8) y
);
    Bool go = True;
    if (hasEn) go = en;
    if (lanes != 0) begin
        assign si.ready = True;
        assign busy = si.valid;
    end
    assign y = go ? a : 0;
endmodule

// Declarations of one name with the same direction and type are one port.
module (Integer mode) mkMerge (
    if (mode == 0)
        input #(8) d
    else if (mode == 1)
        input #(8) d
    output #(8) y
);
    if (mode < 2) assign y = d; else assign y = 0;
endmodule

module (Integer lanes) mkBar (
    if (lanes != 0)
        interface StreamOut#(Bit#(8)) so
    output y
);
    if (lanes != 0) begin
        assign so.valid = True;
        assign so.x = 1;
    end
    assign y = True;
endmodule

module mkCondTop (input #(8) x input g output #(8) y1, y2, y3);
    let u <- mkFoo(2, True);
    let v <- mkFoo(0, False);
    let m0 <- mkMerge(0);
    let m2 <- mkMerge(2);
    let b0 <- mkBar(0);
    assign u.a = x;
    assign v.a = x;
    assign u.en = g;
    assign u.si.valid = g;
    assign u.si.x = x;
    assign m0.d = x;
    // Both ends are absent: nothing to connect.
    v.si <> b0.so;
    assign y1 = u.y;
    assign y2 = v.y;
    assign y3 = m0.y + m2.y;
endmodule

endpackage
