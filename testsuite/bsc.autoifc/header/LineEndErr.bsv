package LineEndErr;

// A package import or export must fit on one line and be the only one.
`ifdef IMPORT_SAME_LINE
import Vector::* import FIFO::*
`elsif EXPORT_NO_COMMA
export mkA mkB
`elsif IMPORT_SPLIT
import Vector
    ::*;
`elsif EXPORT_SPLIT
export Pair
    (..)
`elsif EXPORT_PKG_SPLIT
export FIFO::*, Vector::
    *;
`elsif EXPORT_CLOSE_SPLIT
export Pair(..
    )
`elsif IMPORT_KEYWORD_SPLIT
import
    Vector::*;
`elsif EXPORT_KEYWORD_SPLIT
export
    mkA
`elsif IMPORT_LIST_SPLIT
import Vector::*,
    FIFO::*;
`elsif EXPORT_LIST_SPLIT
export mkA
    , mkB;
`elsif SEMI_SPLIT
export mkA
    ;
`elsif IMPORT_TWICE
import Vector::*; import FIFO::*;
`elsif EXPORT_TWICE
export mkA; export mkB;
`elsif IMPORT_EXPORT
import Vector::*; export Vector::*;
`elsif EXPORT_IMPORT
export Vector::*; import Vector::*;
`endif

endpackage
