package NativeWire;

import NativeWireLib::*;
import Vector::*;

// Wiring through this legacy interface parameter must reach the same
// sink as wiring through the instance name in the parent.
module mkDriveB#(MkWireAddIfc p, Bit#(8) x)(Empty);
    assign p.b = x;
endmodule

typedef struct { Bit#(8) a; } Data deriving (Bits);
interface Legacy;
    method Bit#(8) a;
    method Bit#(8) b;
endinterface

module mkWireParent(input #(8) x input #(1) sel
                    output #(8) y, back, selected output #(1) low);
    let u <- mkWireAdd;
    let aliasIfc = u;
    Data d = Data {a: 0};
    d.a = x;
    assign aliasIfc.a[3:0] = d.a[3:0];
    assign low = u.a[x[5:4]];
    assign u.a[7:4] = u.a[3:0] + 1;
    let connected <- mkDriveB(u, x);
    assign back = aliasIfc.a;
    assign y = u.sum;

    Vector#(2,MkWireAddIfc) us <- replicateM(mkWireAdd);
    Bit#(8) acc = 0;
    for (Integer i=0; i<2; i=i+1) begin
        let p = us[i];
        acc = acc + fromInteger(i+2);
        assign p.a = acc;
        if (i == 0) assign us[i].b = y;
        else assign us[i].b = back;
    end
    let pick = us[sel];
    assign selected = pick.sum + us[sel].a;
endmodule

(* synthesize *)
module mkWireLegacy(Legacy);
    MkWireAddIfc u <- mkWireAdd;
    Legacy old = interface Legacy;
        method a = 0;
        method b = 1;
    endinterface;
    old.a = 3;
    assign u.a = old.a;
    assign u.b = 5;
    method a = u.a;
    method b = u.sum;
endmodule

endpackage
