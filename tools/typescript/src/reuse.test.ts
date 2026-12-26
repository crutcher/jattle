// Tests of tools/typescript/lib/reuse.ts: keys, the closures a key hashes, and the store (#2253).
import { expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { changed, juliaClosure, juliaIdentity, Key, lookup, record, storeDir, treeFiles, tsClosure } from "../lib/reuse.ts";

const scratch = () => mkdtempSync(join(tmpdir(), "reuse-"));

test("a key is its parts, whatever their order, and each part's bytes count", () => {
  const a = new Key().text("cases", "add 1 2").text("crate", "nat");
  const b = new Key().text("crate", "nat").text("cases", "add 1 2");
  expect(a.digest()).toBe(b.digest());
  expect(new Key().text("crate", "nat").text("cases", "add 1 3").digest()).not.toBe(a.digest());
  // A part's name counts too: the same bytes under another name are another key.
  expect(new Key().text("crate", "add 1 2").text("cases", "nat").digest()).not.toBe(a.digest());
  expect(() => new Key().text("crate", "nat").text("crate", "nat")).toThrow("given twice");
});

test("a file's part follows its bytes, and a missing file is a part of its own", () => {
  const dir = scratch();
  try {
    const path = join(dir, "driver");
    const absent = new Key().file("driver", path).digest();
    writeFileSync(path, "one");
    const one = new Key().file("driver", path).digest();
    writeFileSync(path, "two");
    const two = new Key().file("driver", path).digest();
    expect(new Set([absent, one, two]).size).toBe(3);
    writeFileSync(path, "one");
    expect(new Key().file("driver", path).digest()).toBe(one);
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("a tree's part follows every file under it: bytes, names, and files added", () => {
  const dir = scratch();
  try {
    mkdirSync(join(dir, "sub"));
    writeFileSync(join(dir, "a.txt"), "a");
    writeFileSync(join(dir, "sub", "b.txt"), "b");
    expect(treeFiles(dir).map(([p]) => p)).toEqual(["a.txt", "sub/b.txt"]);
    const first = new Key().tree("t", dir).digest();
    writeFileSync(join(dir, "sub", "b.txt"), "B");
    const edited = new Key().tree("t", dir).digest();
    writeFileSync(join(dir, "sub", "b.txt"), "b");
    writeFileSync(join(dir, "sub", "c.txt"), "");
    const added = new Key().tree("t", dir).digest();
    expect(new Set([first, edited, added]).size).toBe(3);
    // Two files that swap their bytes are another tree.
    rmSync(join(dir, "sub", "c.txt"));
    writeFileSync(join(dir, "a.txt"), "b");
    writeFileSync(join(dir, "sub", "b.txt"), "a");
    expect(new Key().tree("t", dir).digest()).not.toBe(first);
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("a TypeScript closure holds what a file imports by path, transitively, less what is skipped", () => {
  const all = tsClosure("tools/typescript/src/difftest.ts");
  expect(all).toContain("tools/typescript/src/difftest.ts");
  expect(all).toContain("tools/typescript/lib/pipes.ts");
  expect(all).toContain("tools/typescript/lib/toolkit.ts");
  expect(all).toContain("tools/typescript/lib/difftest_gens/index.ts");
  expect(all).toEqual([...all].sort());
  const engine = tsClosure("tools/typescript/src/difftest.ts", (p) => p.startsWith("tools/typescript/lib/difftest_gens/"));
  expect(engine.filter((p) => p.includes("difftest_gens"))).toEqual([]);
  expect(engine).toContain("tools/typescript/lib/pipes.ts");
});

test("a Julia closure holds the files beside it that a file names", () => {
  const eval_ = juliaClosure(["tools/julia/difftest/oracle.jl", "tools/julia/difftest/eval.jl"]);
  expect(eval_).toContain("tools/julia/difftest/oracle.jl");
  expect(eval_).toContain("tools/julia/difftest/eval.jl");
  expect(eval_).toContain("tools/julia/difftest/programs.jl");
  // types.jl starts gnorm_case.jl as a process, and includes specificity.jl.
  const types = juliaClosure(["tools/julia/difftest/types.jl"]);
  expect(types).toContain("tools/julia/difftest/gnorm_case.jl");
  expect(types).toContain("tools/julia/difftest/specificity.jl");
  expect(juliaClosure(["tools/julia/difftest/no_such_file.jl"])).toEqual([]);
});

test("Julia's identity is its command line and its binary", () => {
  const dir = scratch();
  try {
    const julia = join(dir, "julia");
    writeFileSync(julia, "1.14");
    const a = juliaIdentity([julia, "-O1"]);
    expect(juliaIdentity([julia, "-O1"])).toBe(a);
    expect(juliaIdentity([julia, "-O2"])).not.toBe(a);
    writeFileSync(julia, "1.14.1");
    expect(juliaIdentity([julia, "-O1"])).not.toBe(a);
    expect(juliaIdentity([join(dir, "none")])).toContain("absent");
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("a pass is found by its key alone, and a miss says which parts changed", () => {
  const dir = scratch();
  try {
    const key = new Key().text("cases", "add 1 2").text("driver", "d1");
    expect(lookup("difftest-nat", key, dir)).toBeNull();
    expect(changed("difftest-nat", key, dir)).toBeNull();
    record("difftest-nat", key, "abc123", "nat: 2 agree, 0 differ", dir);
    const pass = lookup("difftest-nat", key, dir);
    expect(pass?.commit).toBe("abc123");
    expect(pass?.summary).toBe("nat: 2 agree, 0 differ");
    // Another name's store doesn't hold it.
    expect(lookup("difftest-eval", key, dir)).toBeNull();
    const next = new Key().text("cases", "add 1 2").text("driver", "d2").text("oracle", "o");
    expect(lookup("difftest-nat", next, dir)).toBeNull();
    expect(changed("difftest-nat", next, dir)).toEqual(["driver", "oracle"]);
    expect(changed("difftest-nat", key, dir)).toEqual([]);
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("a record that is cut short, or filed under another key, is no pass", () => {
  const dir = scratch();
  try {
    const key = new Key().text("cases", "x");
    mkdirSync(join(dir, "n"), { recursive: true });
    writeFileSync(join(dir, "n", `${key.digest()}.json`), '{"key": "');
    expect(lookup("n", key, dir)).toBeNull();
    writeFileSync(join(dir, "n", `${key.digest()}.json`), JSON.stringify({ key: "other", commit: "c", at: "", summary: "", parts: {} }));
    expect(lookup("n", key, dir)).toBeNull();
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("the store is one folder for every worktree of the clone, or VERNE_REUSE_DIR", () => {
  const before = process.env.VERNE_REUSE_DIR;
  try {
    delete process.env.VERNE_REUSE_DIR;
    expect(storeDir().endsWith("/build/reuse")).toBe(true);
    process.env.VERNE_REUSE_DIR = "/tmp/elsewhere";
    expect(storeDir()).toBe("/tmp/elsewhere");
  } finally {
    if (before === undefined) delete process.env.VERNE_REUSE_DIR;
    else process.env.VERNE_REUSE_DIR = before;
  }
});
