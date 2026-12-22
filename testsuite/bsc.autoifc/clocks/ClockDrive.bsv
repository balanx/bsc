package ClockDrive;

import Clocks::*;

module mkPass(input #(8) a output #(8) y);
    assign y = a + 1;
endmodule

// A drive of an instance input from another clock domain is reported once,
// at the drive, by the port name.
module mkClockDrive(output #(8) z);
    ClockDividerIfc div <- mkClockDivider(2);
    Reg#(Bit#(8)) slow <- mkReg(0, clocked_by div.slowClock, reset_by noReset);
    let u <- mkPass;
    assign u.a = slow;
    assign z = u.y;
endmodule

endpackage
