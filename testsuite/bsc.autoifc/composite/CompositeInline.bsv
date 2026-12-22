package CompositeInline;

import PortProtocol::*;
import PortChildren::*;
import Vector::*;

typedef struct { ByteIn first; ByteIn second; } Pair;

module (Vector#(2,ByteIn) refs) mkDriver(input #(8) x output #(8) y);
    assign refs[0].x = x;
    assign refs[1].x = x+1;
    assign y = refs[1].x;
endmodule

module (Pair refs) mkOther(input #(8) x output #(8) y);
    assign refs.first.x = x;
    assign refs.second.x = x+2;
    assign y = refs.second.x;
endmodule

module mkInline(input #(8) a output #(8) b,c);
    let u <- mkTake;
    let v <- mkTake;
    let w <- mkTake;
    let s <- mkTake;
    let i <- mkDriver(cons(u.d,cons(v.d,nil)));
    let j <- mkOther(Pair {first:w.d,second:s.d});
    assign i.x = a;
    assign j.x = a;
    assign b = i.y + u.y + v.y;
    assign c = j.y + w.y + s.y;
endmodule

endpackage
