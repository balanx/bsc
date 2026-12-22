package CondRun;

import CondPorts::*;
import CondClock::*;
import CondTypes::*;
import StreamIO::*;

module mkCondRun(Empty);
    Reg#(Bit#(8)) tick <- mkReg(0);
    let u <- mkFoo(2, True);
    let v <- mkFoo(0, False);
    let m0 <- mkMerge(0);
    let m2 <- mkMerge(2);
    let c <- mkCdc(noClock);
    let p <- mkTyped#(8);
    let q <- mkTyped#(2);
    let o1 <- mkTypedOut#(1);
    let o2 <- mkTypedOut#(0);
    let g1 <- mkTypedGroup#(8);
    let g2 <- mkTypedGroup#(2);
    let k1 <- mkTypedRule#(8);
    let k2 <- mkTypedRule#(2);
    Bit#(32) wide = {tick, tick, tick, tick};
    Bool g = tick[0] == 1;
    assign u.a = tick;
    assign u.en = g;
    assign u.si.valid = g;
    assign u.si.x = tick;
    assign v.a = tick;
    assign m0.d = tick;
    assign c.d = tick;
    assign p.d = wide;
    assign q.d = g;
    assign o1.a = tick;
    assign o2.a = tick;
    assign g1.si.valid = True;
    assign g1.si.x = truncate(wide);
    assign g2.si.valid = True;
    assign g2.si.x = tick;
    assign k1.d = wide;
    assign k2.d = g;
    Reg#(Bool) lastG <- mkReg(False);
    // Output registers hold the value from the previous cycle.
    Reg#(Bit#(8)) last <- mkReg(0);

    rule check;
        if (u.y != (g ? tick : 0) || v.y != tick || u.busy != g || !u.si.ready ||
            m0.y != tick || m2.y != 0 || c.q != tick ||
            p.y != tick || q.y != (g ? 1 : 0) || o1.q != zeroExtend(tick) || o2.q != (tick == 0) ||
            (tick != 0 && (o1.r != truncate(last) || o2.r != last ||
                           k1.y != last || k2.y != (lastG ? 1 : 0))) ||
            g1.x != truncate(wide) || g2.x != zeroExtend(tick) || !g1.si.ready || g2.si.ready) begin
            $display("FAIL tick %d", tick);
            $finish(1);
        end
        if (tick == 20) begin
            $display("PASS conditional ports");
            $finish(0);
        end
        last <= tick;
        lastG <= g;
        tick <= tick + 1;
    endrule
endmodule

endpackage
