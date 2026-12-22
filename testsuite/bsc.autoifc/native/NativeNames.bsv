package NativeNames;

// Reads of a port are named by the port, not by the wire or register
// that implements it (syntax.md 5.1).
module mkNames(input #(8) x output #(8) y, z, output reg #(8) cnt = 0);
    rule tick;
        cnt <= cnt + (cnt[0] == 1 ? x : 1);
    endrule
    assign y = (cnt[0] == 1 ? x : 1) ^ cnt;
    assign z = (cnt[0] == 1 ? x : 1) & x;
endmodule

endpackage
