import { describe, expect, test } from "bun:test";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  BadModes,
  main,
  cutAtError,
  cutFrames,
  folderDefaults,
  headerModes,
  modesOf,
  normalize,
  parseModes,
  renameAddresses,
  renameGensyms,
  renameWorlds,
  writePaths,
} from "./compare.ts";
import { ROOT } from "../lib/toolkit.ts";

const DATA = join(import.meta.dir, "compare_testdata");
const recorded = (name: string) => readFileSync(join(DATA, name)).toString("latin1");
const PLACE = (name: string) => ({ path: `/home/user/prog/${name}.jl`, home: "/home/user" });

describe("the header", () => {
  test("names modes, by spaces or commas", () => {
    expect(headerModes("# compare: paths frames\nprintln(1)\n")).toEqual(["paths", "frames"]);
    expect(headerModes("# A program.\n\n#compare: worlds,gensyms\nx = 1\n")).toEqual(["worlds", "gensyms"]);
  });
  test("is optional", () => {
    expect(headerModes("# A program.\nprintln(1)\n")).toBeNull();
  });
  test("is refused after code, twice, or with a mode that isn't one", () => {
    expect(() => headerModes("x = 1\n# compare: paths\n")).toThrow(BadModes);
    expect(() => headerModes("# compare: paths\n# compare: frames\n")).toThrow(/second/);
    expect(() => headerModes("# compare: path\n")).toThrow(/no mode `path`/);
  });
  test("keeps `exact` alone, names each mode once, and refuses `structure` until #1537", () => {
    expect(parseModes("exact")).toEqual(["exact"]);
    expect(() => parseModes("exact paths")).toThrow(/alone/);
    expect(() => parseModes("paths paths")).toThrow(/twice/);
    expect(() => parseModes("structure")).toThrow(/#1537/);
    expect(() => parseModes("")).toThrow(BadModes);
  });
});

describe("a program's modes", () => {
  test("the folder defaults are today's rules", () => {
    const d = folderDefaults();
    expect(d.get("tests/conformance/run")).toEqual(["paths", "merged"]);
    expect(d.get("tests/conformance/syntax_errors")).toEqual(["paths"]);
    expect(d.get("tests/conformance/reports")).toEqual(["paths", "frames"]);
  });
  test("its header's, else its folder's, else the fallback", () => {
    expect(modesOf(join(ROOT, "tests/conformance/reports/divide_error.jl"))).toEqual(["paths", "frames"]);
    const dir = mkdtempSync(join(tmpdir(), "compare-"));
    try {
      writeFileSync(join(dir, "a.jl"), "println(1)\n");
      writeFileSync(join(dir, "b.jl"), "# compare: gensyms\nprintln(1)\n");
      expect(modesOf(join(dir, "a.jl"))).toEqual(["exact"]);
      expect(modesOf(join(dir, "a.jl"), ["paths", "frames"])).toEqual(["paths", "frames"]);
      expect(modesOf(join(dir, "b.jl"), ["paths", "frames"])).toEqual(["gensyms"]);
    } finally {
      rmSync(dir, { recursive: true });
    }
  });
  test("every conformance program's header reads", () => {
    for (const folder of ["run", "reports", "syntax_errors", "unsupported"]) {
      for (const f of new Bun.Glob("*.jl").scanSync(join(ROOT, "tests/conformance", folder))) {
        expect(() => modesOf(join(ROOT, "tests/conformance", folder, f))).not.toThrow();
      }
    }
  });
});

describe("each mode on Julia's recorded output", () => {
  test("`paths` writes the program's path FILE, in full and with `~`", () => {
    const out = writePaths(recorded("frames.stderr"), PLACE("frames"));
    expect(out).not.toContain("prog/frames.jl");
    expect(out).toContain("   @ Main FILE:1\n");
    expect(out).toContain("   @ Main FILE:2:8\n");
    expect(out).toContain("in expression starting at FILE:4\n");
    // Another file's path, and no home directory: only the full path.
    expect(writePaths("/home/user/prog/other.jl ~/prog/frames.jl", PLACE("frames"))).toBe("/home/user/prog/other.jl FILE");
    expect(writePaths("~/prog/frames.jl", { path: "/home/user/prog/frames.jl", home: "" })).toBe("~/prog/frames.jl");
  });

  test("`frames` cuts the stack trace, to the line before `in expression starting at`", () => {
    const out = cutFrames(recorded("frames.stderr"));
    expect(out).not.toContain("Stacktrace:");
    expect(out).not.toContain(" [1] g(x::Int64)");
    expect(out.split("\n").slice(-3)).toEqual(["", "in expression starting at /home/user/prog/frames.jl:4", ""]);
    expect(out).toContain("Closest candidates are:\n  h(!Matched::String)\n   @ Main ~/prog/frames.jl:1\n");
    // As the `sed` it replaces: with no end line, to the end.
    expect(cutFrames("a\nStacktrace:\n [1] f\n")).toBe("a");
  });

  test("`paths` and `frames` together give today's reports/ expectation", () => {
    expect(normalize(recorded("frames.stderr"), ["paths", "frames"], PLACE("frames"))).toBe(
      [
        "ERROR: LoadError: MethodError: no method matching h(::Int64)",
        "The function `h` exists, but no method is defined for this combination of argument types.",
        "",
        "Closest candidates are:",
        "  h(!Matched::String)",
        "   @ Main FILE:1",
        "",
        "in expression starting at FILE:4",
        "",
      ].join("\n"),
    );
  });

  test("`worlds` renames world numbers in order of first appearance (#956)", () => {
    const out = renameWorlds(recorded("worlds.stderr"));
    expect(recorded("worlds.stderr")).toContain("@world(Point, 44544:44548)");
    expect(out).toContain("  f(!Matched::@world(Point, 1:2))\n");
    expect(renameWorlds("@world(A, 7:9) @world(B.C, 9:12) @world(A, 7:9)")).toBe("@world(A, 1:2) @world(B.C, 2:3) @world(A, 1:2)");
    expect(renameWorlds("7:9 world(A, 7:9)")).toBe("7:9 world(A, 7:9)");
  });

  test("`gensyms` renames gensym numbers, not closure names", () => {
    expect(renameGensyms(recorded("gensyms.stdout"))).toBe('##1 ##x#2 ##1\nSymbol("##x#2") var"#1#2" #h##0#h##1\n');
  });

  test("`addresses` renames 16-digit hex numbers in order of first appearance", () => {
    expect(renameAddresses(recorded("addresses.stdout"))).toBe(
      "Ptr{Nothing}(0x0000000000000001)\nPtr{Nothing}(0x0000000000000002) Ptr{Nothing}(0x0000000000000001)\n",
    );
    expect(renameAddresses("0x1f 0x00000000000000001")).toBe("0x1f 0x00000000000000001");
  });

  test("`merged` cuts the merged stream before its first `ERROR: `", () => {
    const out = normalize(recorded("merged.both"), ["paths", "merged"], PLACE("merged"));
    expect(Buffer.from(out, "latin1").toString("utf8").split("\n")).toEqual([
      "1",
      expect.stringMatching(/^┌ Warning: Assignment to `x` in soft scope/) as unknown as string,
      "└ @ FILE:4",
      "2",
      "",
    ]);
    expect(cutAtError("ERROR: x\n")).toBe("");
    expect(cutAtError("a\nb\n")).toBe("a\nb\n");
    // Julia's report after a `print` that didn't end its line (run/kwcall_callee_last.jl).
    expect(cutAtError("12ERROR: LoadError: UndefVarError\nStacktrace:\n")).toBe("12");
  });

  test("`exact` changes nothing", () => {
    expect(normalize(recorded("frames.stderr"), ["exact"], PLACE("frames"))).toBe(recorded("frames.stderr"));
  });
});

describe("the command line", () => {
  const run = (args: string[], input = "") => {
    const out: string[] = [];
    const err: string[] = [];
    const [log, error, write] = [console.log, console.error, process.stdout.write];
    console.log = (s: string) => void out.push(`${s}\n`);
    console.error = (s: string) => void err.push(`${s}\n`);
    process.stdout.write = ((b: Buffer) => (out.push(b.toString("latin1")), true)) as typeof process.stdout.write;
    try {
      return { code: main(args, () => Buffer.from(input, "latin1")), out: out.join(""), err: err.join("") };
    } finally {
      [console.log, console.error, process.stdout.write] = [log, error, write];
    }
  };
  const report = join(ROOT, "tests/conformance/reports/divide_error.jl");

  test("`modes` prints each file's modes", () => {
    expect(run(["modes", report])).toEqual({ code: 0, out: `${report}\tpaths frames\n`, err: "" });
  });
  test("`normalize` reads stdin, by the file's modes, as the path given", () => {
    const got = run(["normalize", "--as", "/x/p.jl", report], "at /x/p.jl\nStacktrace:\n [1] f\nin expression starting at /x/p.jl:2\n");
    expect(got).toEqual({ code: 0, out: "at FILE\nin expression starting at FILE:2\n", err: "" });
    expect(run(["normalize", "--as", "/x/p.jl", "--without", "paths", report], "/x/p.jl\n").out).toBe("/x/p.jl\n");
  });
  test("`--merged` needs a `merged` program", () => {
    expect(run(["normalize", "--merged", report], "").code).toBe(2);
    const merged = join(ROOT, "tests/conformance/run/streams_order.jl");
    expect(run(["normalize", "--merged", "--as", "/p.jl", merged], "1\nERROR: x\n").out).toBe("1\n");
  });
  test("a bad mode or call is refused with 2", () => {
    expect(run(["normalize", "--fallback", "nope", report]).code).toBe(2);
    expect(run(["modes"]).code).toBe(2);
  });
});
