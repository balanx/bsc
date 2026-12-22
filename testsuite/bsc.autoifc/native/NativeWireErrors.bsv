package NativeWireErrors;

`ifdef GUARDED
import FIFO::*;
`endif
`ifdef ARRAY
import Vector::*;
`endif

module mkLeaf(input #(8) a output #(8) result);
    assign result = a + 1;
endmodule

module mkDriver#(MkLeafIfc p, Bit#(8) x)(Empty);
    assign p.a = x;
endmodule

`ifdef METHOD_READ
interface Parent;
    method Bit#(8) get;
endinterface
module mkBadMethodRead(Parent);
    let u <- mkLeaf;
`ifdef METHOD_OUTPUT
    method get = u.result;
`else
    method get = u.a;
`endif
    assign u.a = 0;
endmodule
`else
module mkBadWire(input #(8) x output #(8) y);
`ifdef ARRAY
    Vector#(2,MkLeafIfc) us <- replicateM(mkLeaf);
    let sel = x[0];
    let p = us[sel];
`ifdef ARRAY_WRITE
    let drive <- mkDriver(p,x);
`else
    assign us[0].a = x;
    assign us[1].a[3:0] = x[3:0];
    let unused = p.a[x[2:0]];
    assign us[1].a[7:4] = x[7:4];
`endif
    assign y = p.result;
`else
    let u <- mkLeaf;
`ifdef ALIAS
    let p = u;
    assign p.a[3:0] = x[3:0];
    assign u.a[5:2] = x[7:4];
`elsif PARAM
    let driver <- mkDriver(u,x);
    assign u.a = 0;
`elsif UNUSED
    let p = u;
    let unused = p.a;
    assign p.a = x;
`elsif RULE_READ
    assign u.a[3:0] = x[3:0];
    rule check;
        for (Integer i=0; i<8; i=i+1) $display(u.a[i]);
    endrule
    assign u.a[7:4] = x[7:4];
`elsif CALL
    u.a(x);
`elsif EMPTY_CALL
    assign u.a = x;
    let v = u.result();
`elsif LET
    let u.a = x;
`elsif OUTPUT
    assign u.result = 0;
`elsif DYNAMIC
    if (x[0] == 0) assign u.a = 0; else assign u.a = 1;
`elsif DYNAMIC_ALIAS
    let p = x[0] == 0 ? u : u;
    assign p.a = x;
`elsif GUARDED
    FIFO#(Bit#(8)) q <- mkFIFO;
    assign u.a = q.first;
`elsif RULE_DRIVE
    rule bad; u.a = x; endrule
`elsif MISSING
    assign u.a[3:0] = x[3:0];
`elsif READ
    assign u.a = ?;
`elsif UNUSED_READ
    assign u.a = ?;
    let unused = u.result;
`elsif UNREAD
    assign u.a = x;
`elsif CYCLE
    let v <- mkLeaf;
    assign v.a = u.result;
    assign u.a = v.result;
`else
    assign u.a = u.result;
`endif
`ifdef UNREAD
    assign y = x;
`elsif UNUSED_READ
    assign y = x;
`else
    assign y = u.result;
`endif
`endif
endmodule
`endif

`ifdef LEGACY_LOOP
// A loop of a legacy module that drives a port needs a static condition.
interface LoopOut;
    (* always_ready *) method Bit#(8) z;
endinterface
module mkBadLoop(LoopOut);
    let u <- mkLeaf;
    Reg#(Bit#(8)) r <- mkReg(0);
`ifdef LOOP_WHILE
    Integer i = 0;
    while (r != 0 && i < 1) begin assign u.a = 1; i = i + 1; end
`elsif LOOP_STATIC
    for (Integer i = 0; i < 2; i = i + 1) assign u.a[i] = 1;
    assign u.a[7:2] = 0;
`else
    for (Integer i = 0; r != fromInteger(i); i = i + 1) assign u.a = 1;
`endif
    method z = u.result;
endmodule
`endif

endpackage
