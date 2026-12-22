package CondPortTypes;

import StreamIO::*;

module (Integer lanes, Bool hasEn) mkCondFoo (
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

module mkCondParent (input #(8) x output #(8) y1, y2);
    let u <- mkCondFoo(2, True);
    let v <- mkCondFoo(0, False);
    assign u.a = x;
    assign u.en = True;
    assign u.si.valid = False;
    assign u.si.x = 0;
    assign v.a = x;
    assign y1 = u.y;
    assign y2 = v.y;
endmodule

endpackage
