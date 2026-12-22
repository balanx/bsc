package NativeWireLib;

export mkWireAdd;

module mkWireAdd(input #(8) a, b output #(8) sum);
    assign sum = a + b;
endmodule

endpackage
