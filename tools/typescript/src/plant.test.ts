/**
 * Tests of plant.ts and lib/plant.ts (#650), in a temporary root. (Ported from
 * tools/python/plant_test.py, #2116.)
 */
import { afterEach, beforeEach, expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { apply, Interrupted, LOCK, type Plant, PlantError, pyJson, run, type Spec, withPlanting } from "../lib/plant.ts";
import { main } from "./plant.ts";

let root: string;
let lines: string[];

beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), "plant-test-"));
  writeFileSync(join(root, "a.txt"), "x = 1\ny = 2\n");
  writeFileSync(join(root, "b.txt"), "z = 3\n");
  lines = [];
});

afterEach(() => {
  rmSync(root, { recursive: true, force: true });
});

const spec = (plants: Plant[], check = "grep -q 'x = 1' a.txt", caughtIf: string | null = null): Spec => ({ check, caught_if: caughtIf, plants });
const runPlants = (s: Spec, only: string | null = null) => run(root, s, only, (l) => lines.push(l));
const read = (name: string) => readFileSync(join(root, name), "utf8");
const writeLock = (manifest: object) => {
  mkdirSync(dirname(join(root, LOCK)), { recursive: true });
  writeFileSync(join(root, LOCK), pyJson(manifest));
};
const X: Plant = { name: "x", edits: [{ file: "a.txt", old: "x = 1", new: "x = 9" }] };

test("caught by failure and restored", async () => {
  const r = await runPlants(spec([X]));
  expect(r.map(([n, ok]) => [n, ok])).toEqual([["x", true]]);
  expect(read("a.txt")).toBe("x = 1\ny = 2\n");
  expect(existsSync(join(root, LOCK))).toBe(false);
});

test("survivor is reported", async () => {
  const r = await runPlants(spec([{ name: "y", edits: [{ file: "a.txt", old: "y = 2", new: "y = 9" }] }]));
  expect(r.map(([n, ok]) => [n, ok])).toEqual([["y", false]]);
  expect(lines[0]).toContain("SURVIVED y");
});

test("caught_if regex, and plants one at a time", async () => {
  const plants = [X, { name: "z", edits: [{ file: "b.txt", old: "z = 3", new: "z = 9" }] }];
  // Caught when both files show a 9: never, since only one plant is in at a time.
  let r = await runPlants(spec(plants, "cat a.txt b.txt", String.raw`x = 9[\s\S]*z = 9`));
  expect(r.map(([, ok]) => ok)).toEqual([false, false]);
  r = await runPlants(spec(plants, "cat a.txt b.txt", "= 9"));
  expect(r.map(([, ok]) => ok)).toEqual([true, true]);
});

test("text not once plants nothing", async () => {
  writeFileSync(join(root, "a.txt"), "x = 1\nx = 1\n");
  await expect(runPlants(spec([X]))).rejects.toBeInstanceOf(PlantError);
  expect(read("a.txt")).toBe("x = 1\nx = 1\n");
});

test("a live lock refuses", async () => {
  writeLock({ pid: process.ppid, backups: "", files: [] });
  await expect(runPlants(spec([X]))).rejects.toBeInstanceOf(PlantError);
});

test("a dead run's files are restored first", async () => {
  // A run killed with its plant in: a.txt planted, its backup and lock left behind.
  const backup = join(root, "a.bak");
  writeFileSync(backup, "x = 1\ny = 2\n");
  writeFileSync(join(root, "a.txt"), "x = 9\ny = 2\n");
  const dead = spawnSync("sh", ["-c", "echo $$"], { encoding: "utf8" });
  writeLock({ pid: Number(dead.stdout.trim()), backups: "", files: [{ file: join(root, "a.txt"), backup }] });
  const r = await runPlants(spec([{ name: "z", edits: [{ file: "b.txt", old: "z = 3", new: "z = 9" }] }], "false"));
  expect(r.map(([, ok]) => ok)).toEqual([true]);
  expect(read("a.txt")).toBe("x = 1\ny = 2\n");
});

test("interrupt restores", async () => {
  const handlers = process.listenerCount("SIGINT");
  const body = withPlanting(root, ["a.txt"], async () => {
    apply(root, [{ file: "a.txt", old: "x = 1", new: "x = 9" }]);
    throw new Interrupted();
  });
  await expect(body).rejects.toBeInstanceOf(Interrupted);
  expect(read("a.txt")).toBe("x = 1\ny = 2\n");
  expect(existsSync(join(root, LOCK))).toBe(false);
  // The planting's signal handlers are gone once it is left.
  expect(process.listenerCount("SIGINT")).toBe(handlers);
});

test("the backups are removed once every file is restored", async () => {
  let backups = "";
  await withPlanting(root, ["a.txt"], async (p) => {
    backups = p.manifest.backups;
    expect(existsSync(backups)).toBe(true);
    apply(root, [{ file: "a.txt", old: "x = 1", new: "x = 9" }]);
  });
  expect(read("a.txt")).toBe("x = 1\ny = 2\n");
  expect(existsSync(backups)).toBe(false);
});

test("a .py's restore clears its bytecode", async () => {
  writeFileSync(join(root, "m.py"), "V = 1\n");
  const cache = join(root, "__pycache__");
  mkdirSync(cache);
  writeFileSync(join(cache, "m.cpython.pyc"), "planted");
  await runPlants(spec([{ name: "v", edits: [{ file: "m.py", old: "V = 1", new: "V = 2" }] }], "false"));
  expect(existsSync(cache)).toBe(false);
  expect(read("m.py")).toBe("V = 1\n");
});

test("an inline plant takes the whole command", async () => {
  // The command's first word isn't taken for the plants file: `true` survives, `false` catches.
  const args = ["--file", "a.txt", "--old", "x = 1", "--new", "x = 9", "--"];
  const status = (cmd: string[]) => main([...args, ...cmd], root);
  expect(await status(["true"])).toBe(1);
  expect(await status(["grep", "-q", "'x = 1'", "a.txt"])).toBe(0);
  expect(await status(["grep", "-q", "'y = 2'", "a.txt"])).toBe(1);
  expect(read("a.txt")).toBe("x = 1\ny = 2\n");
});
