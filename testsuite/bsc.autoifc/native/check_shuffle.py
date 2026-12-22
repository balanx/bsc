"""Reads see final values: any order of the drives gives the same hardware.

Compile permutations of the same module body and simulate every 8-bit input
against a Python model of the final values."""
from pathlib import Path
from random import Random
from shutil import which
from subprocess import PIPE, STDOUT, run
from tempfile import TemporaryDirectory
import sys

sys.dont_write_bytecode = True

STATEMENTS = [
    "assign u.a = x ^ 8'h5A;",
    "assign y[3:0] = u.b[3:0];",
    "assign y[7:4] = z[3:0];",
    "assign z = u.b + x;",
    "assign w = f(y) ^ z;",
    "assign v.a = w;",
    "assign q = v.b - y;",
]

HEADER = """package Shuffle;
module mkAddOne(input #(8) a output #(8) b);
    assign b = a + 1;
endmodule
module mkShuffle(input #(8) x output #(8) y, z, w, q);
    let u <- mkAddOne;
    let v <- mkAddOne;
    function Bit#(8) f(Bit#(8) p) = p + z;
"""

TB = """module tb;
    reg [7:0] x; wire [7:0] y, z, w, q; integer i;
    mkShuffle dut(.CLK(1'b0), .RST_N(1'b1), .x(x), .y(y), .z(z), .w(w), .q(q));
    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            x = i; #1;
            $display("%0d %0d %0d %0d %0d", i, y, z, w, q);
        end
        $finish;
    end
endmodule
"""

def model(x):
    b = ((x ^ 0x5A) + 1) & 255
    z = (b + x) & 255
    y = ((z & 15) << 4) | (b & 15)
    w = ((y + z) & 255) ^ z
    q = (((w + 1) & 255) - y) & 255
    return y, z, w, q

def run_cmd(*args, cwd):
    p = run(args, cwd=cwd, stdout=PIPE, stderr=STDOUT, text=True, timeout=120)
    if p.returncode:
        raise SystemExit(f"{args} failed:\n{p.stdout}")
    return p.stdout

def check(bsc, order, work):
    (work / "Shuffle.bsv").write_text(
        HEADER + "".join("    " + STATEMENTS[i] + "\n" for i in order) + "endmodule\nendpackage\n")
    run_cmd(bsc, "-verilog", "-u", "-g", "mkShuffle", "Shuffle.bsv", cwd=work)
    (work / "tb.v").write_text(TB)
    run_cmd("iverilog", "-o", "sim", "-f", "mkShuffle.vlist", "tb.v", cwd=work)
    for line in run_cmd("vvp", "sim", cwd=work).splitlines():
        fields = line.split()
        if len(fields) == 5 and fields[0].isdigit():
            x, *got = map(int, fields)
            if tuple(got) != model(x):
                raise SystemExit(f"order {order}: input {x} gives {got}, expected {model(x)}")

def main():
    bsc = sys.argv[1]
    if not which("iverilog") or not which("vvp"):
        print("iverilog not found, skipped")
        return
    rng = Random(2161)
    n = len(STATEMENTS)
    orders = [list(range(n)), list(reversed(range(n)))]
    while len(orders) < 10:
        order = rng.sample(range(n), n)
        if order not in orders:
            orders.append(order)
    for order in orders:
        with TemporaryDirectory() as folder:
            check(bsc, order, Path(folder))
    print(f"PASS {len(orders)} orders")

if __name__ == "__main__":
    main()
