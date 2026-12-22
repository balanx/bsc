"""Rebuilds, filters, options, formats and concurrent readers."""
from pathlib import Path
from shutil import copyfile, which
from concurrent.futures import ThreadPoolExecutor
from subprocess import PIPE, STDOUT, run
import os
import re

from spec_support import HERE, V, command, files, metadata, simulate, snapshot, spec_name, top


def flipped(bsc):
    # Re-reading an old .bo can change the order in which the compiler
    # interns SizeOf and Flipped. A rebuild must not change either the
    # package bytes or the hardware.
    copyfile(HERE.parent / "composite" / "CompositeStream.bsv", "CompositeStream.bsv")
    bsc.build("CompositeStream", root="mkElastic")
    package = Path("bo/CompositeStream.bo")
    original = package.read_bytes()
    manifest = V / "mkElastic.vlist"
    listed = manifest.read_bytes()
    rtl = {V / name: metadata((V / name).read_bytes()) for name in listed.decode().splitlines()}
    assert len(rtl) == 2
    bsc.build("CompositeStream", root="mkElastic", update=False)
    assert manifest.read_bytes() == listed and package.read_bytes() == original
    assert {path: metadata(path.read_bytes()) for path in rtl} == rtl


def filters(bsc):
    top("A", "let u <- mkStage; assign u.x=x; assign y=u.y;")
    for n in ["one", "two"]:
        Path(n).write_text(f'echo "// {n}" >> "$1"\n')
    key = "P::mkOffset|w=8|d=3"
    bsc.build("P", root="")
    # -u does not record the filter commands, so each sequence is a full build.
    for sequence in [("one", "two"), (), ("one",), ("two", "one"), ("one", "two", "one")]:
        flags = [arg for name in sequence for arg in ("-verilog-filter", "sh " + name)]
        bsc.build("A", *flags, update=False)
        _, body = bsc.check(spec_name(key), key)
        assert re.findall(rb"(?m)^// (one|two)$", body) == [s.encode() for s in sequence]
    bsc.build("A", "-verilog-filter", "false", update=False, error="G0121")


def generation_options(bsc):
    copyfile(HERE / "SpecGraph.bsv", "SpecGraph.bsv")
    src = "SpecGraph.bsv"
    for mode in ["-verilog", "-sim"]:
        opts = [bsc.path, mode, "-vdir", "v", "-bdir", "bo", "-g", "mkShort"]
        command(*opts, "-u", src)
        assert "compiling " not in command(*opts, "-u", src)
        # -u does not record the options. A changed option needs a full build.
        command(*opts, "-specialization-max-depth", "1", src, error="G0139")
        assert command(*opts, "-specialization-warn-limit", "1", src).count("G0140") == 1
    copyfile(HERE / "SpecDollar.bsv", "SpecDollar.bsv")
    for flags, child in [([], "mkA$B"), (["-remove-dollar"], "mkA_B")]:
        bsc.build("SpecDollar", *flags, root="mkDollars", update=False)
        assert (V / "mkDollars.vlist").read_text().splitlines() == [child + ".v", "mkDollars.v"]
        bsc.check(child, "SpecDollar::mkA$B")
    bsc.build("SpecDollar", "-D", "CLASH", root="mkDollars", update=False)
    bsc.build("SpecDollar", "-D", "CLASH", "-remove-dollar", root="mkDollars", update=False,
              error="G0141")


def cache_format(bsc):
    Path("BoxLib.bsv").write_text("""package BoxLib;
function Bit#(8) plusOne(Bit#(8) x) = x+1;
endpackage
""")
    top("Box", "assign y=plusOne(x);", "import BoxLib::*;")
    def incompatible(path):
        original = path.read_bytes()
        stamp = path.stat().st_mtime_ns
        path.write_bytes(b"old" + original[3:])
        os.utime(path, ns=(stamp, stamp))
        return snapshot(path)
    lib = Path("BoxLib.bo")
    opt = [bsc.path, "-verilog", "-elab", "-u", "-g", "mkBox", "Box.bsv"]
    command(*opt)
    for invocation in [(bsc.path, "-u", "BoxLib.bsv"), (bsc.path, "-verilog", "-u", "BoxLib.bsv"), opt]:
        incompatible(lib)
        assert "compiling " in command(*invocation)
        assert lib.read_bytes().startswith(b"bsc-bo-")
    old = incompatible(lib)
    bsc.build("Box", "-elab")
    assert snapshot(lib) == old
    assert Path("bo/BoxLib.bo").read_bytes().startswith(b"bsc-bo-")
    Path("BoxLib.bsv").rename("backup")
    command(*opt, error="S0005")
    assert snapshot(lib) == old
    Path("backup").rename("BoxLib.bsv")
    command(*opt)

    # A binary-only middle package must not hide a stale dependency.
    Path("Middle.bsv").write_text("""package Middle;
import BoxLib::*;
function Bit#(8) indirect(Bit#(8) x) = plusOne(x);
endpackage
""")
    top("Above", "assign y=indirect(x);", "import Middle::*;")
    args = [bsc.path, "-u", "Above.bsv"]
    command(*args)
    Path("Middle.bsv").rename("Middle.src")
    middle = snapshot(Path("Middle.bo"))
    incompatible(lib)
    out = command(*args)
    assert out.index("BoxLib.bsv") < out.index("Above.bsv")
    assert snapshot(Path("Middle.bo")) == middle
    assert "compiling " not in command(*args)

    # Both imports must see BoxLib's rebuild, even when the direct path
    # caused it to be visited before the binary-only Middle package.
    Path("Both.bsv").write_text("""package Both;
import BoxLib::*;
import Above::*;
endpackage
""")
    both = [bsc.path, "-u", "Both.bsv"]
    command(*both)
    incompatible(lib)
    out = command(*both)
    assert out.index("BoxLib.bsv") < out.index("Above.bsv") < out.index("Both.bsv"), out
    assert snapshot(Path("Middle.bo")) == middle
    assert "compiling " not in command(*both)

    Path("BoxLib.bsv").rename("BoxLib.src")
    saved = incompatible(lib)
    command(*args, error="S0005")
    assert snapshot(lib) == saved and snapshot(Path("Middle.bo")) == middle


def source_paths(bsc):
    # Different roots, output paths, source paths, comments and line numbers.
    shared = """package Both;
import Helper::*;
module #(numeric w) mkLeaf(input #(w) x, output #(w) y);
    assign y=bump(x);
endmodule
module mkA(input #(8) x, output #(8) y);
    let u <- mkLeaf#(8); assign u.x=x; assign y=u.y;
endmodule
module mkB(input #(8) x, output #(8) y);
    let u <- mkLeaf#(8); assign u.x=x; assign y=u.y;
endmodule
endpackage
"""
    first = None
    for i, (root, extra) in enumerate([("A", []), ("B", []), ("B", ["-g", "mkA"])]):
        d = Path("dir" + str(i))
        d.mkdir()
        (d / "Helper.bsv").write_text('package Helper;\n`include "offset.bsvh"\nendpackage\n')
        (d / "offset.bsvh").write_text("\n" * i + "function Bit#(n) bump(Bit#(n) x) = x+1;\n")
        src = d / "Both.bsv"
        src.write_text("// purely diagnostic line\n"*i + shared)
        args = [bsc.path, "-verilog", "-u", "-bdir", str(d), "-vdir", str(d),
                "-g", "mk" + root, *extra, str(src.resolve())]
        command(*args)
        current = bsc.check(spec_name("Both::mkLeaf|w=8"), "Both::mkLeaf|w=8", d)
        if first is None:
            first = current
        assert current == first, d
        assert "compiling " not in command(*args)
    # A semantic change in the included dependency must still invalidate the child.
    (d / "offset.bsvh").write_text("function Bit#(n) bump(Bit#(n) x) = x+2;\n")
    command(*args)
    changed = bsc.check(spec_name("Both::mkLeaf|w=8"), "Both::mkLeaf|w=8", d)
    assert changed[0] != first[0] and changed[1] != first[1]


def source_positions(bsc):
    # Explicitly printing a position can change the actual data even
    # when comments and ordinary source positions do not affect the key.
    source = """package Location;
module mkLocation(output #(16) y);
    let text = printPosition(getStringPosition("location"));
    assign y = fromInteger(stringLength(text));
endmodule
endpackage
"""
    def shifted(lines):
        Path("Location.bsv").write_text("\n" * lines + source)
        bsc.build("Location", update=False)
        assert "compiling " not in bsc.build("Location")
        return bsc.check("mkLocation", "Location::mkLocation")
    h0, rtl0 = shifted(0)
    h1, rtl1 = shifted(10)
    assert h0 != h1 and rtl0 != rtl1
    def value(rtl):
        return int(re.search(rb"assign y = 16'd(\d+)", rtl)[1])
    assert value(rtl1) == value(rtl0) + 1


def parallel(bsc):
    # A read-only dependency may be used by independent compiler processes.
    lib = Path("lib")
    lib.mkdir()
    bsc.build("P", root="", bdir=lib)
    Path("P.bsv").unlink()
    package = lib / "P.bo"
    original = snapshot(package)
    top("A", "let u <- mkOffset#(8)(3); assign u.x=x; assign y=u.y;")
    dirs = [Path("first"), Path("second")]
    for d in dirs:
        d.mkdir()
    def build_one(d):
        return bsc.build("A", "-p", "+:lib", bdir=d, dest=d)
    package.chmod(0o444)
    lib.chmod(0o555)
    try:
        with ThreadPoolExecutor(len(dirs)) as pool:
            assert all("compiling " in out for out in list(pool.map(build_one, dirs)))
        for d in dirs:
            assert "compiling " not in build_one(d)
            simulate("mkA", 3, d)
    finally:
        lib.chmod(0o755)
        package.chmod(0o644)
    assert list(lib.iterdir()) == [package] and snapshot(package) == original


CASES = (
    flipped, filters, generation_options, cache_format, source_paths, source_positions, parallel,
)
