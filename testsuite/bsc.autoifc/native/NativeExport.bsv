package NativeExport;

import NativeLocal::*;

// The export of mkNativeAdd also exports MkNativeAddIfc(..).
function MkNativeAddIfc identityIfc(MkNativeAddIfc original) = original;

endpackage
