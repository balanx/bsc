"""Checks of separate generation (syntax.md 8) spanning several bsc invocations
in a private directory."""
from pathlib import Path
from shutil import copyfile, which
from tempfile import TemporaryDirectory
import os
import re
import sys

# Running from the source tree must leave only the requested test outputs.
sys.dont_write_bytecode = True
import check_rebuild
from spec_support import Compiler, HERE, V, command, files, fnv, metadata, simulate, snapshot, spec_name, top


def shared(bsc):
    # The direct call and the call through mkStage must share a definition,
    # even from a binary-only package.
    bsc.build("P", root="")
    Path("P.bsv").unlink()
    top("A", "let a <- mkOffset#(8)(3); let b <- mkStage; assign a.x=x; assign b.x=a.y; assign y=b.y;")
    bsc.build("A")
    listing = V / "mkA.vlist"
    child = V / (spec_name("P::mkOffset|w=8|d=3") + ".v")
    bsc.check(child.stem, "P::mkOffset|w=8|d=3")
    assert listing.read_text().splitlines() == [child.name, "mkStage.v", "mkA.v"]
    assert [f.name for f in V.glob("mkOffset_*.v")] == [child.name]
    simulate("mkA", 6)
    top("A", "assign y=x;", "")
    bsc.build("A")
    assert listing.read_text() == "mkA.v\n"
    simulate("mkA", 0)


def hashed_names(bsc):
    def design(name, values):
        lines = []
        prev = "x"
        for i, value in enumerate(values):
            lines.append(f"let u{i} <- mkOffset#(8)({value}); assign u{i}.x = {prev};")
            prev = f"u{i}.y"
        top(name, "\n    ".join(lines + [f"assign y = {prev};"]))

    def check(name, values, dest=V):
        keys = [f"P::mkOffset|w=8|d={n}" for n in dict.fromkeys(values)]
        for key in keys:
            bsc.check(spec_name(key), key, dest)
        lines = (dest / f"mk{name}.vlist").read_text().splitlines()
        assert lines[-1] == f"mk{name}.v", lines
        assert sorted(lines[:-1]) == sorted(spec_name(key) + ".v" for key in keys), lines
        simulate(f"mk{name}", sum(values), dest)

    # The name of a key depends on nothing else: not on the order of the
    # instances, nor on the files that an earlier build left behind.
    for values in [[3, 5, 3], [5, 3, 5], [7, 9, 7]]:
        design("Chain", values)
        bsc.build("Chain")
        check("Chain", values)
        assert "compiling " not in bsc.build("Chain")
    # A clean build and a reused directory have identical modules.
    clean = Path("clean")
    clean.mkdir()
    bsc.build("Chain", dest=clean, bdir=clean)
    check("Chain", values, clean)
    for f in clean.glob("*.v"):
        assert metadata(f.read_bytes()) == metadata((V / f.name).read_bytes()), f
    # Another compilation may share the directory. Its shared key has the
    # same file, so the manifest of the first root is still valid.
    shared = V / (spec_name("P::mkOffset|w=8|d=7") + ".v")
    before = metadata(shared.read_bytes())
    design("Other", [7, 11])
    bsc.build("Other")
    check("Other", [7, 11])
    assert metadata(shared.read_bytes()) == before
    check("Chain", [7, 9, 7])
    # A smaller design leaves an unused file in the directory and its list.
    design("Chain", [7, 7])
    bsc.build("Chain")
    check("Chain", [7, 7])
    assert (V / (spec_name("P::mkOffset|w=8|d=9") + ".v")).exists()


def module_names(bsc):
    # (* setModuleName *) names a specialization, also after its first
    # native submodule instance. Its children keep their default names.
    Path("Named.bsv").write_text("""package Named;
module #(numeric w) mkCore(input #(w) x output #(w) y);
    rule show; $display("%s", genModuleName); endrule
    assign y = x + 1;
endmodule
module #(numeric w) mkFifo(input #(w) x output #(w) y);
    String nm = (valueOf(w) == 8) ? "fifo_byte" : "fifo_w" + integerToString(valueOf(w));
    (* setModuleName = nm *)
    let c <- mkCore#(w);
    assign c.x = x;
    assign y = c.y;
endmodule
module #(numeric w) mkLast(input #(w) x output #(w) y);
    assign y = x + 2;
    (* setModuleName = "last_" + integerToString(valueOf(w)) *)
endmodule
module #(numeric w) mkLate(input #(w) x output #(w) y);
    let c <- mkCore#(w);
    (* setModuleName = "late_" + integerToString(valueOf(w)) *)
    assign c.x = x; assign y = c.y;
endmodule
endpackage
""")
    top("Names", """let a <- mkFifo#(8);
    let b <- mkFifo#(16);
    let c <- mkCore#(8);
    let d <- mkLast#(8);
    let e <- mkLate#(8);
    assign a.x = x; assign b.x = zeroExtend(a.y); assign c.x = truncate(b.y);
    assign d.x = c.y; assign e.x = d.y; assign y = e.y;""", "import Named::*;")
    bsc.build("Names")
    core8, core16 = spec_name("Named::mkCore|w=8"), spec_name("Named::mkCore|w=16")
    for name, key in [("fifo_byte", "Named::mkFifo|w=8"), ("fifo_w16", "Named::mkFifo|w=16"),
                      (core8, "Named::mkCore|w=8"), (core16, "Named::mkCore|w=16"),
                      ("last_8", "Named::mkLast|w=8"), ("late_8", "Named::mkLate|w=8")]:
        bsc.check(name, key)
    assert (V / "mkNames.vlist").read_text().splitlines() == [
        f"{core8}.v", "fifo_byte.v", f"{core16}.v", "fifo_w16.v", "last_8.v", "late_8.v", "mkNames.v"]
    body = (V / "mkNames.v").read_text()
    assert all(f"{m} {i}(" in body for m, i in [("fifo_byte", "a"), ("fifo_w16", "b"),
                                              (core8, "c"), ("last_8", "d"), ("late_8", "e")]), body
    # genModuleName gives the final name, default or given.
    assert f'"{core8}"' in (V / f"{core8}.v").read_text()
    simulate("mkNames", 6)

    def bad(body, error, *words):
        top("Bad", body, "import Named::*;\n" + extra)
        out = " ".join(bsc.build("Bad", update=False, error=error).split())
        assert all(w in out for w in words), out

    # The name is fixed by genModuleName or by a first (* setModuleName *).
    extra = f"""module #(numeric w) mkAsked(input #(w) x output #(w) y);
    messageM("name " + genModuleName);
    (* setModuleName = "asked" *)
    assign y = x;
endmodule
module #(numeric w) mkTwice(input #(w) x output #(w) y);
    (* setModuleName = "once" *)
    (* setModuleName = "twice" *)
    assign y = x;
endmodule
module #(numeric w) mkIllegal(input #(w) x output #(w) y);
    (* setModuleName = "9-bad" *)
    assign y = x;
endmodule
module #(numeric w) mkKeyword(input #(w) x output #(w) y);
    (* setModuleName = "wire" *)
    assign y = x;
endmodule
module #(numeric w) mkSame(input #(w) x output #(w) y);
    (* setModuleName = "same" *)
    assign y = x;
endmodule
module #(numeric w) mkTaken(input #(w) x output #(w) y);
    (* setModuleName = "{core8}" *)
    assign y = x;
endmodule
module #(numeric w) (String s) mkDynamic(input #(w) x output #(w) y);
    Reg#(Bool) r <- mkReg(False);
    (* setModuleName = r ? s : "dyn" *)
    assign y = x;
endmodule"""
    bad("let u <- mkAsked#(8); assign u.x=x; assign y=u.y;", "G0146",
        "Bad::mkAsked|w=8", spec_name("Bad::mkAsked|w=8"))
    bad("let u <- mkTwice#(8); assign u.x=x; assign y=u.y;", "G0146", "once")
    bad("let u <- mkIllegal#(8); assign u.x=x; assign y=u.y;", "G0146", "9-bad")
    bad("let u <- mkKeyword#(8); assign u.x=x; assign y=u.y;", "G0146", '"wire"', "keyword")
    bad("let u <- mkDynamic#(8)(\"s\"); assign u.x=x; assign y=u.y;", "G0146", "elaboration time")
    bad("""let u <- mkSame#(8); let v <- mkSame#(16);
    assign u.x=x; assign v.x=zeroExtend(x); assign y=u.y;""", "G0141",
        "same", "mkSame|w=8", "mkSame|w=16")
    bad("""let c <- mkCore#(8); let u <- mkTaken#(8);
    assign c.x=x; assign u.x=x; assign y=u.y+c.y;""", "G0141", core8, "mkTaken|w=8")

    # Only a specialization is named: a root, an alias, a module without
    # arguments, an inlined module or a legacy module keeps its name.
    Path("Ignored.bsv").write_text("""package Ignored;
module mkPlain(input #(8) x output #(8) y);
    (* setModuleName = "plain" *)
    assign y = x;
endmodule
module #(numeric w) mkTarget(input #(w) x output #(w) y);
    (* setModuleName = "target" *)
    assign y = x;
endmodule
module mkAlias = mkTarget#(8);
module (function Bit#(8) f(Bit#(8) z)) mkInline(input #(8) x output #(8) y);
    (* setModuleName = "inline" *)
    assign y = f(x);
endmodule
interface Old; (* always_ready *) method Bit#(8) value; endinterface
module mkOld(Old);
    (* setModuleName = "old" *)
    method value = 1;
endmodule
module mkIgnored(input #(8) x output #(8) y);
    let p <- mkPlain;
    let a <- mkAlias;
    let i <- mkInline(id);
    Old o <- mkOld;
    assign p.x = x; assign a.x = p.y; assign i.x = a.y; assign y = i.y + o.value;
endmodule
endpackage
""")
    out = bsc.build("Ignored", root="mkIgnored")
    assert out.count("G0147") == 4, out
    assert {p.stem for p in V.glob("*.v")} >= {"mkPlain", "mkAlias", "mkIgnored"}
    assert not {"plain", "target", "inline", "old"} & {p.stem for p in V.glob("*.v")}


def cross_package(bsc):
    Path("Q.bsv").write_text("""package Q;
module #(numeric w) (Integer d) mkOffset(input #(w) x output #(w) y);
    assign y = x - fromInteger(d);
endmodule
endpackage
""")
    for p, q, delta in [("P", "Q", 3), ("Q", "P", -3), ("P", "Q", 3)]:
        top("X", f"""let a <- {p}::mkOffset#(8)(3);
    let b <- {q}::mkOffset#(8)(3);
    let c <- {p}::mkOffset#(8)(1+2);
    assign a.x=x; assign b.x=a.y; assign c.x=b.y; assign y=c.y;""", "import P::*;\nimport Q::*;")
        flags = ("-elab", "-specialization-warn-limit", "1")
        out = bsc.build("X", *flags)
        assert "G0140" not in out
        names = {pkg: spec_name(f"{pkg}::mkOffset|w=8|d=3") for pkg in (p, q)}
        for pkg, name in names.items():
            bsc.check(name, f"{pkg}::mkOffset|w=8|d=3")
        assert {f.stem for f in V.glob("mkOffset_*.v")} == set(names.values())
        body = (V / "mkX.v").read_text()
        assert all(f"{names[pkg]} {inst}(" in body for pkg, inst in [(p, "a"), (q, "b"), (p, "c")])
        assert "compiling " not in bsc.build("X", *flags)
        simulate("mkX", delta)


def recursion(bsc):
    copyfile(HERE / "SpecGraph.bsv", "SpecGraph.bsv")
    top("Recursive", "let u <- mkTree(2); assign u.x=x; assign y=u.y;", "import SpecGraph::*;")
    out = bsc.build("Recursive", "-specialization-warn-limit", "1")
    assert out.count("G0140") == 1, out
    trees = [spec_name(f"SpecGraph::mkTree|n={n}") for n in range(3)]
    for n, name in enumerate(trees):
        bsc.check(name, f"SpecGraph::mkTree|n={n}")
    assert (V / "mkRecursive.vlist").read_text().splitlines() == [
        *(name + ".v" for name in trees), "mkRecursive.v"]
    for mode in ["-verilog", "-sim"]:
        for first, flags in [("first", ["-D", "LONG_FIRST"]), ("second", [])]:
            dest = Path(mode[1:] + first)
            dest.mkdir()
            cmd = [bsc.path, mode, "-u", "-vdir", str(dest), "-bdir", str(dest),
                   *flags, "-g", "mkDeep", "-specialization-max-depth"]
            out = command(*cmd, "2", "SpecGraph.bsv", error="G0139")
            path = ("mkDeep (SpecGraph::mkDeep) -> " + first + " (SpecGraph::mkShort) -> "
                    "tap_t (SpecGraph::mkTree|n=1) -> a (SpecGraph::mkTree|n=0)")
            assert path in " ".join(out.split()), out
            command(*cmd, "3", "SpecGraph.bsv")
            ext = ".v" if mode == "-verilog" else ".ba"
            assert {p.stem for p in dest.glob("*" + ext)} == {"mkDeep", "mkShort", trees[0], trees[1]}


def feedback(bsc):
    Path("Paths.bsv").write_text("""package Paths;
module (Integer k) mkLane(input #(8) x output #(8) y);
    if (k == 0) assign y = x;
    else begin
        Reg#(Bit#(8)) r <- mkReg(0);
        rule tick; r <= x; endrule
        assign y = r;
    end
endmodule
module mkLoop(output #(8) y);
    let u <- mkLane(`K);
    assign u.x = u.y;
    assign y = u.y;
endmodule
endpackage
""")
    for mode in ("-verilog", "-sim"):
        opts = [bsc.path, mode, "-u", "-g", "mkLoop", "-bdir", "bo", "-vdir", "v"]
        command(*opts, "-D", "K=0", "Paths.bsv", error="G0032")
        command(*opts, "-D", "K=1", "Paths.bsv")


def occupied(bsc):
    # The output directory belongs to the compiler. A file with a generated
    # name is replaced. Other files are left alone.
    key = 'P::mkTag|tag="333"'
    name = spec_name(key)
    top("First", 'let u <- mkTag("333"); assign u.x=x; assign y=u.y;')
    old = V / "mkTag_0.v"
    old.write_text("// previous naming scheme\n")
    path = V / (name + ".v")
    path.write_text(f"module {name}; endmodule\n")
    bsc.build("First")
    bsc.check(name, key)
    assert old.read_text() == "// previous naming scheme\n"


def reserved(bsc):
    taken = spec_name('P::mkTag|tag="333"')
    ext = f"""interface Ext;
    (* always_ready *) method Bit#(8) value();
endinterface
import "BVI" {taken} =
module mkExt(Ext);
    default_clock clk(CLK);
    default_reset rst(RST_N);
    method OUT value();
    schedule value CF value;
endmodule"""
    top("BVI", 'let a <- mkTag("333"); assign a.x=x; let b <- mkExt; assign y=a.y+b.value;', "import P::*;\n" + ext)
    top("Fixed", f'let a <- mkTag("333"); assign a.x=x; let b <- {taken}; assign y=a.y+b.z;',
        f"import P::*;\nmodule {taken}(output #(8) z); assign z=0; endmodule")
    for name in ["BVI", "Fixed"]:
        out = bsc.build(name, error="G0141")
        assert 'P::mkTag|tag="333"' in out and taken in out, out

    # A literal BVI name in an unselected branch does not occupy a name.
    top("Switch", "let u <- mkSelect(0); assign u.x=x; assign y=u.y;", "import P::*;\n" + ext + """
module (Integer k) mkSelect(input #(8) x output #(8) y);
    if (k == 0) begin
        let a <- mkTag("333"); assign a.x=x; assign y=a.y;
    end else begin
        let b <- mkExt; assign y=b.value;
    end
endmodule
""")
    bsc.build("Switch")
    bsc.check(taken, 'P::mkTag|tag="333"')
    simulate("mkSwitch", 3)


def bluesim(bsc):
    top("A", "let u <- mkStage; assign u.x=x; assign y=u.y;")
    command(bsc.path, "-sim", "-u", "-bdir", "bo", "-g", "mkA", "A.bsv")
    assert {p.stem for p in Path("bo").glob("*.ba")} == {"mkA", spec_name("P::mkOffset|w=8|d=3"), "mkStage"}
    assert not list(V.iterdir())


def boundaries(bsc):
    top("A", "let u <- mkStage; assign u.x=x; assign y=u.y;")
    # -v names each module by its key and the position of its instance. A
    # Bluesim build leaves the Verilog files current for -u.
    for mode, rebuilt in (("-verilog", True), ("-sim", True), ("-verilog", False)):
        args = [bsc.path, mode, "-v", "-u", "-vdir", "v", "-bdir", "bo", "-g", "mkA", "A.bsv"]
        expected = ["A::mkA", "P::mkStage", "P::mkOffset|w=8|d=3"]
        out = command(*args)
        assert re.findall(r"native ports: direct (\S+) at ", out) == (expected if rebuilt else []), out
        assert "native ports:" not in command(*args)
    simulate("mkA", 3)


def effects(bsc):
    bsc.build("SpecEffects", root="mkEffects")
    assert Path("children.txt").read_text().splitlines() == ["3", "4"]
    assert Path("parent.txt").read_text().splitlines() == ["before", "after"]
    three, four = (spec_name(f"SpecEffects::mkLog|n={n}") for n in (3, 4))
    assert (V / "mkEffects.v").read_text().count(three + " ") == 2
    bsc.check(three, "SpecEffects::mkLog|n=3")
    bsc.check(four, "SpecEffects::mkLog|n=4")
    saved = [snapshot(Path(p)) for p in ("parent.txt", "children.txt")]
    assert "compiling " not in bsc.build("SpecEffects", root="mkEffects")
    assert saved == [snapshot(Path(p)) for p in ("parent.txt", "children.txt")]
    simulate("mkEffects", 10)


def sources(bsc):
    # Forcing an instance before forwarding it must preserve its origin.
    Path("Seed.bsv").write_text("""package Seed;
typeclass Weight#(type t);
    function Integer weight(t x);
endtypeclass
module #(type t) mkSeed(output #(8) y) provisos (Weight#(t), Bits#(t,n));
    t z = unpack(0);
    assign y = fromInteger(weight(z) + valueOf(n));
endmodule
endpackage
""")
    impl = """package Impl;
import Seed::*;
import Datum::*;
instance Weight#(Word);
    function Integer weight(Word w) = 5;
endinstance
endpackage
"""
    wrd = "package Datum; typedef struct { Bit#(8) x; } Word deriving(Bits); endpackage\n"
    Path("Datum.bsv").write_text(wrd)
    Path("Impl.bsv").write_text(impl)
    top("Test", """Word w = unpack(0);
    messageM(integerToString(weight(w)));
    let u <- mkIndirect#(Word);
    assign y = u.y + x;""", """import Seed::*;
import Datum::*;
import Impl::*;
module #(type t) mkIndirect(output #(8) y) provisos (Weight#(t), Bits#(t,n));
    let a <- mkSeed#(t);
    assign y = a.y;
endmodule""")
    key = "Seed::mkSeed|t=Datum::Word"
    child = spec_name(key)
    bsc.build("Test")
    prev, _ = bsc.check(child, key)
    test = Path("Test.bsv")
    test.write_text(test.read_text().replace("endpackage", "function Integer unused() = 1;\nendpackage"))
    bsc.build("Test")
    assert bsc.check(child, key)[0] == prev
    for f, code, delta in [("Impl", impl.replace("= 5", "= 6"), 14),
                           ("Datum", wrd.replace("Bit#(8)", "Bit#(9)"), 15)]:
        Path(f + ".bsv").write_text(code)
        bsc.build("Test")
        cur, _ = bsc.check(child, key)
        assert cur != prev, f
        simulate("mkTest", delta)
        prev = cur


def implementations(bsc):
    # Instance origins qualify both providers and edges. A different
    # implementation must not satisfy another branch of the same design.
    Path("Seed.bsv").write_text("""package Seed;
typeclass Weight#(type t);
    function Integer weight(t x);
endtypeclass
module #(type t) mkSeed(output #(8) y) provisos (Weight#(t), Bits#(t,n));
    t z = unpack(0);
    assign y = fromInteger(weight(z));
endmodule
endpackage
""")
    Path("Datum.bsv").write_text(
        "package Datum; typedef struct { Bit#(8) x; } Word deriving(Bits); endpackage\n")
    # The generic and specific instances can legally coexist in the top
    # package. Each child was compiled with just its own instance in scope.
    for name, value, typ in [("A", 5, "a"), ("B", 9, "Word")]:
        Path("Impl" + name + ".bsv").write_text(f"""package Impl{name};
import Seed::*;
import Datum::*;
instance Weight#({typ});
    function Integer weight({typ} w) = {value};
endinstance
endpackage
""")
        top(name, "let u <- mkSeed#(Word); assign y=x+u.y;",
            f"import Seed::*; import Datum::*; import Impl{name}::*;")
    top("Both", "let a <- mkA; let b <- mkB; assign a.x=x; assign b.x=x; assign y=a.y+b.y;",
        "import A::*; import B::*;")
    for mode in ["-verilog", "-sim"]:
        out = command(bsc.path, mode, "-u", "-vdir", "v", "-bdir", "bo", "-g", "mkBoth",
                      "Both.bsv", error="G0148")
        assert all(k in out for k in ["Seed::mkSeed|t=Datum::Word", "ImplA::", "ImplB::"]), out


def legacy_roots(bsc):
    # A legacy module may instantiate native modules only as a synthesis
    # root, such as a testbench. Its package records that, so an importer
    # cannot instantiate it either.
    Path("Mid.bsv").write_text("""package Mid;
import P::*;
interface Legacy;
    (* always_ready *) method Bit#(8) value;
endinterface
(* synthesize *) module mkMid(Legacy);
    let a <- mkTag("333");
    assign a.x = 5;
    method value = a.y;
endmodule
(* synthesize *) module mkInner(Legacy);
    method value = 7;
endmodule
endpackage
""")
    Path("Tb.bsv").write_text("""package Tb;
import P::*;
(* synthesize *) module mkTb(Empty);
    let u <- mkOffset#(8)(3);
    Reg#(Bit#(8)) c <- mkReg(4);
    Reg#(Bit#(2)) t <- mkReg(0);
    assign u.x = c;
    rule check;
        t <= t + 1;
        if (t == 2) begin $display("y=%0d", u.y); $finish(0); end
    endrule
endmodule
endpackage
""")
    for mode in ["-verilog", "-sim"]:
        opts = [bsc.path, mode, "-u", "-vdir", "v", "-bdir", "bo"]
        command(*opts, "-g", "mkTb", "Tb.bsv")
        if mode == "-sim" or which("iverilog"):
            link = [bsc.path, mode, "-vdir", "v", "-bdir", "bo", "-e", "mkTb", "-o", "run"]
            if mode == "-verilog":
                link += ["-vsim", "iverilog", "v/mkTb.vlist"]
            command(*link)
            assert "y=7" in command("./run")
    # In the same package, and from another package.
    Path("Same.bsv").write_text(Path("Mid.bsv").read_text().replace("package Mid;", "package Same;")
        .replace("endpackage", "(* synthesize *) module mkUser(Legacy); Legacy m <- mkMid; method value = m.value; endmodule\nendpackage"))
    out = " ".join(bsc.build("Same", root="", error="G0145").split())
    assert "mkMid" in out and "mkUser" in out, out
    bsc.build("Mid", root="")
    assert "mkMid = { NativeChildren }" in command(str(HERE.parents[2] / "src" / "comp" / "dumpbo"), "bo/Mid.bo")
    top("Outer", "Legacy m <- mkMid; assign y = x + m.value;", "import Mid::*;")
    out = " ".join(bsc.build("Outer", error="G0145").split())
    assert "mkMid" in out and "mkOuter" in out, out
    # A separately compiled legacy module without native modules is an
    # external module of a native root. Its file is not in the manifest.
    top("Use", "Legacy m <- mkInner; assign y = x + m.value;", "import Mid::*;")
    bsc.build("Use")
    assert (V / "mkUse.vlist").read_text().splitlines() == ["mkUse.v"]
    simulate("mkUse", 7, external=["mkInner.v"])


def fixed_names(bsc):
    # No key parameters are left after removing the clock/reset wires.
    original = Path("P.bsv").read_text()
    taken = spec_name('P::mkTag|tag="333"')
    for i, (formal, actual) in enumerate([("Clock c", "c"), ("Reset r", "r"),
                                          ("Clock c, Reset r", "c,r")]):
        for reverse in (False, True):
            dest = Path(f"rtl{i}{reverse}")
            dest.mkdir()
            inst = ['let a <- mkTag("333");', f"let b <- {taken}({actual});"]
            if reverse:
                inst.reverse()
            Path("P.bsv").write_text(original.replace("endpackage", f"""
module ({formal}) {taken}(input #(8) x output #(8) y); assign y=x; endmodule
module mkTop(input #(8) x output #(8) y);
    Clock c <- exposeCurrentClock;
    Reset r <- exposeCurrentReset;
    {' '.join(inst)}
    assign a.x=x; assign b.x=a.y; assign y=b.y;
endmodule
endpackage"""))
            out = bsc.build("P", dest=dest, root="mkTop", update=False, error="G0141")
            assert f"P::{taken}" in out and 'P::mkTag|tag="333"' in out, out

    top("Foreign", "Old a <- mkExternal; Old b <- mkLocal; assign y=x+a.value+b.value;", """
interface Old; (* always_ready *) method Bit#(8) value; endinterface
import "BVI" mkLocal = module mkExternal(Old);
    default_clock clk(CLK);
    default_reset rst(RST_N);
    method OUT value();
    schedule value CF value;
endmodule
(* synthesize *) module mkLocal(Old); method value=2; endmodule
""")
    bsc.build("Foreign", error="G0141")

    top("Dollar", "Old u <- mkOld$X; let a <- mkLeaf$X; assign y=x+u.value+a.y;", """
module mkLeaf$X(output #(8) y); assign y=1; endmodule
interface Old; (* always_ready *) method Bit#(8) value; endinterface
(* synthesize *) module mkOld$X(Old);
    method value=2;
endmodule
""")
    bsc.build("Dollar", "-elab", "-remove-dollar")
    assert "compiling " not in bsc.build("Dollar", "-elab", "-remove-dollar")
    assert Path("bo/mkOld$X.ba").exists() and (V / "mkOld_X.v").exists()
    if which("iverilog"):
        command(bsc.path, "-verilog", "-bdir", "bo", "-e", "mkDollar", "-vsim", "iverilog",
                "v/mkDollar.vlist")


def noinline(bsc):
    Path("Functions.bsv").write_text("""package Functions;
(* noinline *) function Bit#(8) plus1(Bit#(8) x) = x + 1;
endpackage
""")
    top("Funcs", "assign y=plus1(x);", "import Functions::*;")
    bsc.build("Funcs")
    # plus1 is generated by the compilation of Functions. It is an
    # external module for this root, with its own manifest.
    assert (V / "mkFuncs.vlist").read_text().splitlines() == ["mkFuncs.v"]
    assert (V / "module_plus1.vlist").read_text().splitlines() == ["module_plus1.v"]
    (V / "module_plus1.v").unlink()
    bsc.build("Funcs")
    assert (V / "module_plus1.v").exists()
    assert "compiling " not in bsc.build("Funcs")
    simulate("mkFuncs", 1, external=["module_plus1.v"])
    # A noinline function of the same package is listed.
    top("Local", "assign y=plus2(x);", "(* noinline *) function Bit#(8) plus2(Bit#(8) x) = x + 2;")
    bsc.build("Local")
    assert (V / "mkLocal.vlist").read_text().splitlines() == ["module_plus2.v", "mkLocal.v"]
    simulate("mkLocal", 2)

    # A Classic foreign function with ports becomes the same backend
    # call as a noinline function. Only plus1 has a generated definition.
    top("External", "let d = forkL(2, x); assign y = plus1(d[0]);",
        "import Functions::*; import Fork::*;")
    bsc.build("External")
    assert (V / "mkExternal.vlist").read_text().splitlines() == ["mkExternal.v"]
    assert "Fork" in (V / "mkExternal.v").read_text()
    fork = HERE.parents[2] / "src" / "Verilog" / "Fork.v"
    simulate("mkExternal", 1, external=[fork, "module_plus1.v"])

# The DejaGnu runner also uses this list. A misspelled group must not
# succeed just because no test was selected.
CASES = {case.__name__: case for case in (
    shared, hashed_names, module_names, cross_package, recursion, feedback, occupied, reserved,
    bluesim, boundaries, effects, sources, implementations,
    legacy_roots, fixed_names, noinline, *check_rebuild.CASES,
)}


if __name__ == "__main__":
    if sys.argv[1:] == ["--list"]:
        print(" ".join(CASES))
        sys.exit(0)
    if len(sys.argv) < 2:
        sys.exit("Usage: check_files.py BSC [GROUP ...] or check_files.py --list")
    groups = sys.argv[2:] or CASES
    for name in groups:
        if name not in CASES:
            sys.exit(f"Unknown specialization test group: {name}")
    bsc = Compiler(sys.argv[1])
    # Generated Bluesim launchers find bluetcl through PATH.
    os.environ["PATH"] = str(Path(bsc.path).parent) + os.pathsep + os.environ.get("PATH", "")
    for name in groups:
        with TemporaryDirectory() as folder:
            old = Path.cwd()
            try:
                os.chdir(folder)
                V.mkdir()
                Path("bo").mkdir()
                for src in ["P.bsv", "SpecEffects.bsv"]:
                    copyfile(HERE / src, src)
                CASES[name](bsc)
                print("PASS", name)
            finally:
                os.chdir(old)
