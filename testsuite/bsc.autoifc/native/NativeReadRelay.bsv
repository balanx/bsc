package NativeReadRelay;

// No native declarations here. The callback's argument becomes an
// interface only when a different package instantiates this function.
function Bit#(8) applyRead(function Bit#(8) f(t q), t p) = f(p);

// The same package can also receive a reader that has already captured
// its interface. Neither argument here is itself an interface.
function Bit#(8) applyCount(function Bit#(8) f(Integer i), Integer n) = f(n);

module mkApplyCount#(function Bit#(8) f(Integer i), Integer n)(Empty);
    let unused = f(n);
endmodule

// Projected calls may refer to an untyped local function argument or
// an action result. Neither name exists at the outer observation site.
interface ReaderAction;
    method ActionValue#(Bit#(8)) read();
endinterface
module mkScopedReader#(function Bit#(8) f(Bit#(8) i), ReaderAction src)(ReaderAction);
    function localRead(pair);
        match {.x, .y} = pair;
        return f(x + y);
    endfunction
    method ActionValue#(Bit#(8)) read();
        let i <- src.read();
        return localRead(tuple2(f(i), 8'd1));
    endmethod
endmodule

endpackage
