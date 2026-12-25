package SpecAliasClocks;

import SpecRootClock::*;

// An alias can fix a clock or reset even if it is the only parameter.
// Selecting the original module with -g would keep the extra ports.
module (Clock c2) mkOptionalClock (
    if (c2 != noClock) output #(8) withClock
    output #(8) y
);
    if (c2 != noClock) assign withClock = 42;
    assign y = (c2 == noClock) ? 1 : 0;
endmodule

module (Reset r2) mkOptionalReset (
    if (r2 != noReset) output #(8) withReset
    output #(8) y
);
    if (r2 != noReset) assign withReset = 42;
    assign y = (r2 == noReset) ? 2 : 0;
endmodule

module mkClockOff = mkOptionalClock(noClock);
module mkResetOff = mkOptionalReset(noReset);

// Fix both arguments of an imported module with Clock and Integer parameters.
module mkFoo5 = mkRootValue(noClock, 5);

// Type synonyms and ordinary package bindings follow the same rules.
typedef Clock MyClock;
typedef Reset MyReset;
module (MyClock c2, MyReset r2, Integer k) mkBoth (output #(8) y);
    assign y = (c2 == noClock && r2 == noReset) ? fromInteger(k) : 0;
endmodule
Clock offClock = noClock;
Reset offReset = noReset;
module mkBothOff = mkBoth(offClock, offReset, 7);

module mkAliasClocks (output #(8) y);
    let a <- mkClockOff;
    let b <- mkResetOff;
    let c <- mkFoo5;
    let d <- mkBothOff;
    assign y = a.y + b.y + c.y + d.y;
endmodule

endpackage
