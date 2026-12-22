package NativeClosureLib;
import NativeCallbackBox::*;

module mkClosureLeaf(input #(8) a output #(8) o);
    assign o = a;
endmodule

function Bit#(1) readBit(MkClosureLeafIfc p, Integer i) = p.a[i];

function Reader make(MkClosureLeafIfc p);
    function Bit#(1) localRead(Integer i) = p.a[i];
    return localRead;
endfunction

function Box makeBox(MkClosureLeafIfc p);
    let q = p;
    function Bit#(1) localRead(Integer i) = q.a[i];
    return Box {get: localRead};
endfunction

function Bit#(1) zero(Integer i) = 0;

function Reader choose(Maybe#(MkClosureLeafIfc) source);
    case (source) matches
        tagged Valid .p: begin
            function Bit#(1) localRead(Integer i) = p.a[i];
            return localRead;
        end
        default: return zero;
    endcase
endfunction

endpackage
