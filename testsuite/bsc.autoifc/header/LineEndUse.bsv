// No package declaration, so the last export below is followed by the
// end of the file (syntax.md 4.3).
import LineEndLib::*

module mkLineEndTop (input #(8) x output #(8) y);
    let u <- mkLineEnd;
    Pair p = unpack(x);
    assign u.x = {p.b, p.a};
    assign y = u.y;
endmodule

export mkLineEndTop
