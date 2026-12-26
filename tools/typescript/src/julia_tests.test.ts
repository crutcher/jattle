// Tests of tools/typescript/src/julia_tests.ts and lib/julia_tests.ts (#2551).
import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { extract, type Extracted, type FileShape } from "../lib/julia_tests.ts";
import { juliaCommand, juliaVersion, referenceJulia, ROOT } from "../lib/toolkit.ts";
import { formatPassing, judge, type Outcome, parseFiles, parsePassing, programHash, ratchet, statusOf, survey, tally, type Verdict } from "./julia_tests.ts";

const DATA = join(ROOT, "tools", "typescript", "src", "julia_tests_testdata");
const shape = () => JSON.parse(readFileSync(join(DATA, "sample.json"), "utf8")) as FileShape;
const sample = () => extract(shape(), readFileSync(join(DATA, "test", "sample.jl")), "Julia X");
const byId = (xs: Extracted[]) => new Map(xs.map((x) => [x.id.replace("test/sample.jl:", ""), x]));
/** A program's text after its header line. */
const body = (x: Extracted | undefined) => x?.program?.split("\n").slice(1).join("\n");

test.skipIf(juliaVersion() !== referenceJulia())("the fixture's shape is what the reader gives (needs the reference Julia)", () => {
  const [cmd = "", ...args] = juliaCommand(join(ROOT, "tools", "julia", "julia_tests_read.jl"), DATA, "test/sample.jl");
  const done = Bun.spawnSync([cmd, ...args], { cwd: ROOT });
  expect(done.exitCode).toBe(0);
  expect(JSON.parse(done.stdout.toString())).toEqual(shape());
});

test("a test with nothing but Base is the print of its value, in its testset's `let`", () => {
  const x = byId(sample()).get("8");
  expect(x?.need).toBe("literal");
  expect(body(x)).toBe("let\n    println(repr(1 + 1 == 2))\nend\n");
  expect(x?.program?.split("\n")[0]).toBe("# @test at test/sample.jl:8 of Julia X, extracted by tools/typescript/src/julia_tests.ts (#2551)");
});

test("@test_throws runs the expression last, so the program ends with its error", () => {
  const x = byId(sample()).get("9");
  expect(x?.kind).toBe("throws");
  expect(body(x)).toBe("let\n    div(1, 0)\nend\n");
});

test("setup is the statements that define what the test needs, and no others", () => {
  const xs = byId(sample());
  expect(body(xs.get("17"))).toBe("let\n    a = 3\n    b = 4\n    println(repr(a + 1 == b))\nend\n");
  expect(xs.get("17")?.need).toBe("setup");
});

test("a statement that changes a needed name in place is setup; one that only reads it is not", () => {
  const xs = byId(sample());
  expect(body(xs.get("19"))).toBe("let\n    a = 3\n    v = [1]\n    push!(v, a)\n    println(repr(length(v) == 2))\nend\n");
  expect(body(xs.get("18"))).not.toContain("push!");
});

test("a helper the test calls comes from the file's top level; one it doesn't call is left out", () => {
  const x = byId(sample()).get("18");
  expect(x?.need).toBe("helpers");
  expect(body(x)).toBe("double(x) = 2x\nlet\n    a = 3\n    println(repr(double(a) == 6))\nend\n");
  expect(x?.program).not.toContain("unused");
});

test("a `@testset … for` is its loop; a plain `for` keeps the statements that continue it", () => {
  const xs = byId(sample());
  expect(body(xs.get("23"))).toBe("for T in (Int8, Int16)\n    println(repr(T(1) + T(1) == 2))\nend\n");
  expect(xs.get("23")?.need).toBe("wrapped");
  expect(body(xs.get("28"))).toBe("for x in (1, 2)\n    x == 2 && continue\n    println(repr(x == 1))\nend\n");
});

test("@inferred is dropped, its expression kept, in the test and in a `let`'s header", () => {
  expect(body(byId(sample()).get("32"))).toBe("double(x) = 2x\nlet y = (identity(2))\n    println(repr((double(y)) == 4))\nend\n");
});

test("an `if`'s first branch keeps its header; a test in an `else` is skipped", () => {
  const xs = byId(sample());
  expect(body(xs.get("36"))).toBe("if true\n    println(repr(1 < 2))\nend\n");
  expect(xs.get("38")).toMatchObject({ skip: "else" });
});

test("keywords go to the call, as Test adds them; `broken=` is skipped", () => {
  const xs = byId(sample());
  expect(body(xs.get("41"))).toBe("println(repr((≈)(0.1 + 0.2, 0.3; atol=1e-12)))\n");
  expect(xs.get("42")).toMatchObject({ skip: "broken" });
});

test("a name from a package keeps the file's `using` lines; a test inside a function is skipped", () => {
  const xs = byId(sample());
  expect(xs.get("43")?.need).toBe("package");
  expect(body(xs.get("43"))).toBe("using Random\nprintln(repr(randstring() isa String))\n");
  expect(xs.get("46")).toMatchObject({ skip: "function" });
});

test("every test of the file is accounted for, in line order", () => {
  expect(sample().map((x) => x.line)).toEqual([8, 9, 17, 18, 19, 23, 28, 32, 36, 38, 41, 42, 43, 46]);
});

test("files.txt pins a commit and lists files; without a commit it is an error", () => {
  const sha = "31c5bbd047612f15edd28bc59753774b3a217f99";
  expect(parseFiles(`# c\ncommit ${sha}\ntest/int.jl  # why\n\ntest/tuple.jl\n`)).toEqual({ commit: sha, files: ["test/int.jl", "test/tuple.jl"] });
  expect(() => parseFiles("test/int.jl\n")).toThrow("pins no commit");
});

test("passing.txt round-trips, sorted by id", () => {
  const set = new Map([["test/b.jl:2", "bb"], ["test/a.jl:10", "aa"]]);
  const text = formatPassing(set);
  expect(text.split("\n").filter((l) => !l.startsWith("#"))).toEqual(["test/a.jl:10\taa", "test/b.jl:2\tbb", ""]);
  expect(parsePassing(text)).toEqual(set);
  expect(programHash("x")).toHaveLength(16);
});

test("a run's status is `ok`, or its error's first line", () => {
  expect(statusOf(0, "")).toBe("ok");
  expect(statusOf(1, "ERROR: LoadError: DivideError: integer division error\nStacktrace:\n")).toBe("DivideError: integer division error");
  expect(statusOf(1, "ERROR: not supported by verne yet\n")).toBe("not supported by verne yet");
  expect(statusOf(137, "")).toBe("exit 137");
});

test("the verdict: agree, differ, refused, and the extractor's own failures", () => {
  const o = (status: string, stdout = "", timedOut = false): Outcome => ({ status, stdout, timedOut });
  expect(judge("test", o("ok", "true\n"), o("ok", "true\n"), "/p.jl").verdict).toBe("agree");
  expect(judge("test", o("ok", "0.30000000000000004\n"), o("ok", "0.30000000000000004\n"), "/p.jl").verdict).toBe("agree");
  expect(judge("test", o("ok", "true\n"), o("ok", "false\n"), "/p.jl").verdict).toBe("differ");
  expect(judge("test", o("ok", "true\n"), o("not supported by verne yet"), "/p.jl")).toEqual({ verdict: "refused", detail: "(unnamed)" });
  expect(judge("test", o("ok"), o("not supported by verne yet: foreign call `f`"), "/p.jl").detail).toBe("foreign call `f`");
  expect(judge("test", o("UndefVarError: `x` not defined"), o("ok"), "/p.jl").verdict).toBe("julia_error");
  expect(judge("throws", o("ok"), o("ok"), "/p.jl").verdict).toBe("no_throw");
  expect(judge("throws", o("DivideError: integer division error"), o("DivideError: integer division error"), "/p.jl").verdict).toBe("agree");
  expect(judge("test", o("ok", "true\n"), o("timeout", "", true), "/p.jl").verdict).toBe("timeout");
});

test("the expected-pass set: a member that fails or changes is bad; one no longer given is missing; agreement outside is fresh", () => {
  const v = (id: string, verdict: Verdict["verdict"], hash: string): Verdict => ({ id, verdict, hash, detail: "" });
  const passing = new Map([["t/a.jl:1", "h1"], ["t/a.jl:2", "h2"], ["t/a.jl:3", "h3"], ["t/a.jl:4", "h4"], ["t/b.jl:1", "h5"]]);
  const vs = [v("t/a.jl:1", "agree", "h1"), v("t/a.jl:2", "refused", "h2"), v("t/a.jl:3", "agree", "new"), v("t/a.jl:5", "agree", "h6"), v("t/a.jl:6", "differ", "h7")];
  const r = ratchet(passing, ["t/a.jl"], vs);
  expect(r.bad.map((x) => x.id)).toEqual(["t/a.jl:2", "t/a.jl:3"]);
  expect(r.missing).toEqual(["t/a.jl:4"]);
  expect(r.fresh.map((x) => x.id)).toEqual(["t/a.jl:5"]);
});

test("the tally counts verdicts, then refusals and skips by reason", () => {
  const vs: Verdict[] = [
    { id: "a", verdict: "refused", detail: "(unnamed)", hash: "" },
    { id: "b", verdict: "refused", detail: "(unnamed)", hash: "" },
    { id: "c", verdict: "agree", detail: "", hash: "" },
    { id: "d", verdict: "skipped", detail: "else", hash: "" },
  ];
  expect(tally(vs)).toBe("refused\t2\nagree\t1\nskipped\t1\n\nrefused, by what Verne names:\n  2\t(unnamed)\n\nnot extracted, by why:\n  1\telse\n");
});

test("the survey counts each group's tests by kind, need and skip", () => {
  const rows = survey(sample()).trimEnd().split("\n").map((l) => l.split("\t"));
  const head = rows[0] ?? [];
  const all = rows.find((r) => r[0] === "= all") ?? [];
  const at = (c: string) => all[head.indexOf(c)];
  expect(rows.map((r) => r[0])).toEqual(["group", "= Base", "= all", "test"]);
  expect([at("@test"), at("@throws"), at("literal"), at("helpers"), at("skip:else"), at("skip:function")]).toEqual(["13", "1", "3", "2", "1", "1"]);
});
