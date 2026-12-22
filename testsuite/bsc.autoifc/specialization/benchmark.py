"""Optional, standalone timing and RTL comparison for native port boundaries."""
from argparse import ArgumentParser
from pathlib import Path
import re
from statistics import median
from subprocess import PIPE, STDOUT, run
from tempfile import TemporaryDirectory
from time import perf_counter


def design(case):
    if case == "group":
        leaf = """import StreamIO::*;
(* no_default_reset *)
module (Integer k) mkLane(interface StreamIn#(Bit#(8)) si interface StreamOut#(Bit#(8)) so);
    assign si.ready = so.ready;
    assign so.valid = si.valid;
    assign so.x = si.x + fromInteger(k);
endmodule"""
        main = ["import StreamIO::*;", "import Leaves::*;", "(* no_default_reset *)",
                "module mkMain(interface StreamIn#(Bit#(8)) x interface StreamOut#(Bit#(8)) y);"]
        main.extend(f"    let u{i} <- mkLane({i});" for i in range(32))
        main.append("    x <> u0.si;")
        main.extend(f"    u{i}.so <> u{i+1}.si;" for i in range(31))
        main.append("    u31.so <> y;")
    else:
        leaf = """module #(numeric w) (Integer k) mkLane(input #(w) x output #(w) y);
  Reg#(Bit#(w)) r <- mkReg(0);
  rule tick;
    r <= x + fromInteger(k+1);
  endrule
  assign y = r;
endmodule"""
        main = ["import Leaves::*;", "module mkMain(input #(64) x output #(64) y);",
                "    Bit#(64) v = x;"]
        for i in range(32):
            w = 32 if case == "fixed" else 8 + i
            main.append(f"    let u{i} <- mkLane#({w})({i}); assign u{i}.x = truncate(v); v = zeroExtend(u{i}.y);")
        main.append("    assign y = v;")
    return ("package Leaves;\n" + leaf + "\nendpackage\n",
            "\n".join(["package Main;", *main, "endmodule", "endpackage", ""]))


def normalized_rtl(files):
    # These three designs have a unique k per lane. Match full keys first,
    # then normalize the spelling of each instance's module reference.
    modules, names = {}, {}
    for path in files:
        text = path.read_text()
        key = re.search(r"(?m)^// key: (.+)$", text)[1]
        assert key not in modules, key
        modules[key] = "\n".join(" ".join(line.split()) for line in text.splitlines()
                                 if line.strip() and not line.lstrip().startswith("//"))
        if key.startswith("Leaves::mkLane|"):
            names[path.stem] = "mkLane_" + re.search(r"\|k=(\d+)", key)[1]
    return {key: re.sub(r"\bmkLane_\w+", lambda m: names[m[0]], body)
            for key, body in modules.items()}


def sample(case, compiler, verbose):
    with TemporaryDirectory() as folder:
        work = Path(folder)
        leaf, main = design(case)
        (work / "Leaves.bsv").write_text(leaf)
        (work / "Main.bsv").write_text(main)
        args = [compiler, "-verilog", "-u", "-no-show-timestamps", "-g", "mkMain", "Main.bsv"]
        if verbose:
            args.insert(1, "-v")

        def compile_main():
            start = perf_counter()
            p = run(args, cwd=work, stdout=PIPE, stderr=STDOUT, text=True, timeout=240)
            elapsed = perf_counter() - start
            if p.returncode:
                raise RuntimeError(p.stdout[-2000:])
            return elapsed, p.stdout

        first, log = compile_main()
        files = list(work.glob("*.v"))
        assert len(files) == 33, (case, compiler, len(files))
        stamps = {p: p.stat().st_mtime_ns for p in files}
        again, second = compile_main()
        assert "compiling " not in second and stamps == {p: p.stat().st_mtime_ns for p in files}
        if verbose:
            return log, normalized_rtl(files)
        return first, again


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("bsc", type=Path, help="current bsc executable")
    parser.add_argument("--baseline", type=Path, help="earlier bsc with // key: headers")
    parser.add_argument("--runs", type=int, default=5, help="number of samples per compiler")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    tools = {"current": args.bsc.absolute()}
    if args.baseline:
        tools["baseline"] = args.baseline.absolute()
    print("case        tool       cold (s)  repeat -u (s)")
    for case in ("fixed", "vary", "group"):
        log, rtl = sample(case, tools["current"], True)
        assert log.count("native ports: direct ") == 33
        if args.baseline:
            _, previous = sample(case, tools["baseline"], True)
            assert rtl.keys() == previous.keys(), case
            for key in rtl:
                assert rtl[key] == previous[key], (case, key)
        results = {name: [] for name in tools}
        for i in range(args.runs):
            for name in (tools if i % 2 == 0 else reversed(list(tools))):
                results[name].append(sample(case, tools[name], False))
        for name, times in results.items():
            cold, repeat = map(median, zip(*times))
            print(f"{case:11} {name:9} {cold:9.3f} {repeat:14.3f}", flush=True)


if __name__ == "__main__":
    main()
