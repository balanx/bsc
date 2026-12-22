package NativeConnect;

import Vector::*;

// The rule that drives an instance input belongs to the parent and is named
// by the port: connect_u_a, connect_us_1_ci_0_x, connect_p_u_a.
interface Lane;
    input Bit#(8) x;
    output Bit#(8) y;
endinterface

module mkPass(input #(8) a, interface Vector#(2, Lane) ci output #(8) y);
    assign y = a + ci[0].x + ci[1].x;
    for (Integer i = 0; i < 2; i = i + 1) assign ci[i].y = ci[i].x;
endmodule

// Inlined: it has a function parameter.
module (function Bit#(8) f(Bit#(8) v)) mkWrap(input #(8) x output #(8) y);
    let u <- mkPass;
    assign u.a = f(x);
    assign u.ci[0].x = 0;
    assign u.ci[1].x = 0;
    assign y = u.y;
endmodule

function Bit#(8) inc(Bit#(8) v) = v + 1;

module mkConnect(input #(8) v output #(8) z);
    Vector#(2, MkPassIfc) us;
    for (Integer i = 0; i < 2; i = i + 1) begin
        us[i] <- mkPass;
        assign us[i].a = v;
        assign us[i].ci[0].x = v;
        assign us[i].ci[1].x = 1;
    end
    let p <- mkWrap(inc);
    assign p.x = us[0].y + us[1].y;
    assign z = p.y;
endmodule

endpackage
