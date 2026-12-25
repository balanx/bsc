// No package declaration here either. The import names the other file's
// package, and the annotation uses its exported interface.
import NativeNoPkgLib::*;

module mkNoPkgTop (input #(8) x, y output #(8) z);
    MkNoPkgAddIfc#(8) u <- mkNoPkgAdd#(8);
    assign u.a = x;
    assign u.b = y;
    assign z = u.sum;
endmodule
