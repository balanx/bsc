// No package declaration: the package is NativeNoPkgLib, named after the
// file (syntax.md 4.3). Without an export list everything is exported,
// including the generated interface MkNoPkgAddIfc.
module #(numeric w) mkNoPkgAdd (input #(w) a, b output #(w) sum);
    assign sum = a + b;
endmodule
