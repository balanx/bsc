"""Setup and independent file/RTL checks for the specialization tests."""
from pathlib import Path
from shutil import which
from subprocess import PIPE, STDOUT, run
import os
import re

HERE = Path(__file__).resolve().parent
V = Path("v")


def command(*args, error=None):
    result = run(args, stdout=PIPE, stderr=STDOUT, text=True, timeout=90)
    if (result.returncode != 0) != bool(error) or (error and error not in result.stdout):
        raise AssertionError(f"{args} returned {result.returncode}\n{result.stdout}")
    return result.stdout


def top(name, body, imports="import P::*;"):
    Path(name + ".bsv").write_text(f"""package {name};
{imports}
module mk{name}(input #(8) x output #(8) y);
    {body}
endmodule
endpackage
""")


def fnv(data):
    h = 0xcbf29ce484222325
    for byte in data:
        h = ((h ^ byte) * 0x100000001b3) & 0xffffffffffffffff
    return f"{h:016x}"


def spec_name(key):
    """The default name of a specialization (syntax.md 8.3): the module
    name and the FNV-1a hash of the key, mixed by the fmix64 finalizer."""
    h = int(fnv(key.encode()), 16)
    for m in (0xff51afd7ed558ccd, 0xc4ceb9fe1a85ec53):
        h = ((h ^ (h >> 33)) * m) & 0xffffffffffffffff
    return f"{key.split('|', 1)[0].split('::')[-1]}_{h ^ (h >> 33):016x}"


def metadata(data, legacy=False):
    # A native module names its key for the reader. A legacy module has
    # the header of upstream BSC. The body follows the leading comments,
    # which hold the time stamp.
    data = data.replace(b"\r\n", b"\n")
    assert b"// content-hash:" not in data and b"// bsc-module:" not in data, data[:500]
    keys = re.findall(rb"(?m)^// key: ([^\n]+)\n", data)
    assert len(keys) == (0 if legacy else 1), data[:500]
    key = None if legacy else keys[0].decode()
    body = re.sub(rb"\A(?://[^\n]*\n)*\n*", b"", data)
    return key, fnv(body), body


def snapshot(path):
    return path.read_bytes(), path.stat().st_mtime_ns


def files(directory):
    # Every file below an output directory.
    return sorted(p for p in Path(directory).rglob("*") if p.is_file())


def simulate(name, delta, dest=V, external=()):
    if not which("iverilog") or not which("vvp"):
        return
    (dest / "tb.sv").write_text(f"""module tb;
    reg [7:0] x; wire [7:0] y; integer i;
    {name} dut(.CLK(1'b0), .RST_N(1'b1), .x(x), .y(y));
    initial begin
        for (i=0; i<256; i=i+1) begin
            x=i; #1;
            if (y !== ((i+{delta}) & 255)) $fatal(1, "input %d, output %d", i, y);
        end
        $display("PASS"); $finish;
    end
endmodule
""")
    here = Path.cwd()
    try:
        os.chdir(dest)
        command("iverilog", "-g2012", "-s", "tb", "-o", "sim", "-f", name + ".vlist", *external, "tb.sv")
        assert "PASS" in command("vvp", "sim")
    finally:
        os.chdir(here)


class Compiler:
    def __init__(self, path):
        self.path = str(Path(path).absolute())

    def build(self, name, *flags, root=None, dest=V, update=True, error=None, bdir="bo"):
        args = ["-verilog", "-vdir", str(dest), "-bdir", str(bdir)]
        if update:
            args.append("-u")
        if root is None:
            root = "mk" + name
        if root:
            args += ["-g", root]
        return command(self.path, *args, *flags, name + ".bsv", error=error)

    def check(self, name, key, dest=V):
        actual, digest, body = metadata((dest / (name + ".v")).read_bytes())
        assert actual == key, (name, actual, key)
        assert b"module " + name.encode() + b"(" in body, name
        return digest, body
