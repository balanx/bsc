package NativeRange;

import Vector::*;

typedef union tagged { Bit#(8) Wide; void Nil; } Word deriving (Bits);
typedef struct { Word data; Bool flag; } Record deriving (Bits);

module mkPackedLeaf(input Word a output #(9) bits);
    assign bits = pack(a);
endmodule

interface WordIn;
    input Word x;
endinterface

module mkPackedGroup(interface WordIn d output #(9) bits);
    assign bits = pack(d.x);
endmodule

module mkRangeUnion(input #(8) x interface WordIn src output Word y, unused
                    output #(9) expected, child, direct, grouped
                    output Either#(Bit#(8),Bit#(2)) choice
                    output #(9) expectedChoice output Record rec);
    Word t = tagged Wide x;
    assign y = t;
    assign unused = ?;
    assign expected = pack(t);
    let u <- mkPackedLeaf;
    assign u.a = t;
    assign child = u.bits;
    let a <- mkPackedGroup;
    let b <- mkPackedGroup;
    assign a.d.x = src.x;
    b.d <> src;
    assign direct = a.bits;
    assign grouped = b.bits;
    Either#(Bit#(8),Bit#(2)) e = tagged Left x;
    assign choice = e;
    assign expectedChoice = pack(e);
    assign rec.data = t;
    assign rec.flag = True;
endmodule

module mkLane(input #(8) a output #(8) echo);
    assign echo = a;
endmodule

module mkRangeDynamic(input #(8) x input #(1) sel
                      output #(8) y, bits, masked output #(2) slice
                      output #(4) sparse output #(1) selected
                      output Vector#(2,Bit#(8)) lanes
                      output #(16) children, readback, registers
                      output reg Vector#(2,Bit#(8)) stored = replicate(0));
    Bit#(3) j = zeroExtend(x[1:0]);
    assign y[4:0] = x[4:0];
    assign slice = y[j+1:j];
    assign y[7:5] = x[7:5];

    // Two disjoint runtime ranges on the same port.
    assign bits[j] = x[7];
    assign bits[j+4] = x[6];
    Bit#(2) odd = sel == 0 ? 1 : 3;
    assign sparse[odd] = x[5];
    assign selected = sparse[odd];
    assign sparse[0] = x[4];
    assign sparse[2] = x[3];

    // The lowered XOR inverts a subword. Its low bit is always one.
    Bit#(3) oddIndex = (x[2:0] & 3'b110) ^ 3'b011;
    assign masked[oddIndex] = x[7];
    for (Integer i = 0; i < 8; i = i+2)
        assign masked[i] = 1;

    assign lanes[sel] = x;
    Vector#(2,Reg#(Bit#(8))) regs <- replicateM(mkReg(0));
    assign registers = {regs[1],regs[0]};
    rule update;
        regs[sel] <= x;
        stored[sel] <= x;
    endrule

    Vector#(2,MkLaneIfc) us <- replicateM(mkLane);
    let target = us[sel];
    assign target.a = x;
    assign children = {us[1].echo,us[0].echo};
    assign readback = {us[1].a,us[0].a};
endmodule

module mkRangeReads(input #(8) x output #(8) y output #(4) reads);
    Bit#(3) a = zeroExtend(x[1:0]);
    Bit#(3) b = {1'b0,x[1:0]};
    Bit#(3) c = x[2:0] & 3'b011;
    Bit#(3) d = x[5] == 1 ? 3'd1 : 3'd3;
    assign y[3:0] = x[3:0];
    assign reads = {y[a],y[b],y[c],y[d]};
    assign y[7:4] = x[7:4];
endmodule

endpackage
