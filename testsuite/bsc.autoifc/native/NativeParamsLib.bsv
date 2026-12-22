package NativeParamsLib;

export mkOffset, mkIdentity, mkTag, mkMixed, peek, readLow;

module #(numeric w) (Integer delta) mkOffset(input #(w) a output #(w) y);
    assign y = a + fromInteger(delta);
endmodule

module #(type t) mkIdentity(input t x output t y);
    assign y = x;
endmodule

module #(numeric type n, type t string type s) (Integer d Bool flag)
       mkTag(input t a output t result output #(n) tag);
    assign result = a;
    assign tag = fromInteger(d + ((flag && stringOf(s) == "ok") ? 1 : 0));
endmodule

module (Clock c2, Reset r2) mkMixed(output reg #(8) count = 0);
    rule tick;
        count <= count + 1;
    endrule
    Reg#(Bit#(8)) r <- mkReg(0, clocked_by c2, reset_by r2);
    rule shadow;
        r <= r + 1;
    endrule
endmodule

function Bit#(8) peek(MkOffsetIfc#(8) p) = p.a;
function Bit#(4) readLow(MkOffsetIfc#(8) p) = p.a[3:0];

endpackage
