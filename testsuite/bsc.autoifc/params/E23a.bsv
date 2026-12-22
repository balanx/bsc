package E23a;

// does BSV accept chained argument lists f(a)(b) today?
function Bit#(8) add2(Bit#(8) x, Bit#(8) y) = x + y;

function Bit#(8) useCurry();
   function Bit#(8) f(Bit#(8) a) = add2(a, 1);
   return f(2) + add2(3)(4);
endfunction

endpackage
