// Tests of tools/typescript/lib/antt.ts (#1819), with a stand-in `antt` in a project made for the test.
import { afterAll, beforeAll, expect, test } from "bun:test";
import { spawn } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { AnttError, anttBinary, anttNf, specProject } from "../lib/antt.ts";

let dir = "";
let project = "";
const saved = { SPEC_PROJECT: process.env.SPEC_PROJECT, RATTLE: process.env.RATTLE };

beforeAll(() => {
  dir = mkdtempSync(join(tmpdir(), "antt_test-"));
  project = join(dir, "project");
  mkdirSync(join(project, "src"), { recursive: true });
  process.env.SPEC_PROJECT = project;
  process.env.RATTLE = join(dir, "rattle");
  const antt = anttBinary();
  mkdirSync(join(antt, ".."), { recursive: true });
  // The stand-in: `antt nf FILE NAME` prints the name, the file's text and where its cache is; the
  // name `bad` fails.
  writeFileSync(
    antt,
    '#!/bin/sh\n[ "$3" = bad ] && { echo "out of bad"; echo "no bad" >&2; exit 3; }\n' +
      'printf "%s in %s, cache %s\\n" "$3" "$(cat "$2")" "$ANTT_CACHE_DIR"\n',
  );
  chmodSync(antt, 0o755);
});

afterAll(() => {
  for (const [k, v] of Object.entries(saved)) if (v === undefined) delete process.env[k];
  else process.env[k] = v;
  rmSync(dir, { recursive: true, force: true });
});

test("the project and antt are where the environment says", () => {
  expect(specProject()).toBe(project);
  expect(anttBinary()).toBe(join(dir, "rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt"));
});

test("each name's normal form, in the module the lines make, written as the project's src/Try.antt", () => {
  expect(anttNf(["a = 1", "b = 2"], ["a", "b"])).toEqual([
    `a in a = 1\nb = 2, cache ${join(project, "cache")}\n`,
    `b in a = 1\nb = 2, cache ${join(project, "cache")}\n`,
  ]);
  expect(readFileSync(join(project, "src/Try.antt"), "utf8")).toBe("a = 1\nb = 2");
});

test("a run that fails is an AnttError with its stdout and stderr, and the names after it don't run", () => {
  let error: unknown;
  try {
    anttNf(["x"], ["bad", "a"]);
  } catch (e) {
    error = e;
  }
  expect(error).toBeInstanceOf(AnttError);
  expect((error as Error).message).toBe("out of bad\nno bad\n");
});

test("it waits for a lock that Python's fcntl.flock holds on Try.lock, and doesn't touch Try.antt meanwhile", () => {
  const ready = join(dir, "locked");
  // As the Python tools' antt_nf did: lock Try.lock, write Try.antt, and hold the lock a while.
  const holder = spawn("python3", [
    "-c",
    [
      "import fcntl, pathlib, sys, time",
      "p = pathlib.Path(sys.argv[1])",
      "lock = open(p / 'Try.lock', 'w')",
      "fcntl.flock(lock, fcntl.LOCK_EX)",
      "(p / 'src' / 'Try.antt').write_text('python')",
      "pathlib.Path(sys.argv[2]).write_text('')",
      "time.sleep(1.5)",
      "print((p / 'src' / 'Try.antt').read_text())",
    ].join("\n"),
    project,
    ready,
  ]);
  let held = "";
  holder.stdout.on("data", (b: Buffer) => (held += b.toString()));
  const exited = new Promise((resolve) => holder.on("exit", resolve));
  while (!existsSync(ready)) Bun.sleepSync(10);
  const start = performance.now();
  const outs = anttNf(["ts"], ["t"]);
  const waited = performance.now() - start;
  expect(outs).toEqual([`t in ts, cache ${join(project, "cache")}\n`]);
  expect(waited).toBeGreaterThan(1000);
  return exited.then(() => expect(held).toBe("python\n"));
});
