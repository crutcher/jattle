// Re-record from the original sources, or open existing files in
// another process. Compare the complete sessions, including source.
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { strict as assert } from "node:assert";
import { Recording, here, read } from "./file";
import { Walk } from "./walk";

function make(dir: string, name: string, path: string, args: string[] = []) {
  const file = dir + "/" + name + ".crash";
  const p = Bun.spawnSync([process.execPath, here + "/record.ts", path, "--out", file, ...args],
    { stdout: "pipe", stderr: "pipe" });
  if (!p.success) throw Error(p.stderr.toString());
  const output = p.stdout.toString();
  assert.equal(output, name === "local_callee_no_method" ? "2\n" : "");
  console.log(p.stderr.toString().trim());
}

export function session(walk: Walk, commands: string[]) {
  const lines = [walk.display()];
  for (const cmd of commands) lines.push("reopen> " + cmd, walk.command(cmd));
  return lines.join("\n") + "\n";
}

function play(dir: string, record: boolean) {
  const conformance = resolve(here, "../../../../tests/conformance/run");
  const cases = [
    ["bool_divide", "DivideError"], ["field_tuple", "FieldError"],
    ["local_callee_no_method", "MethodError"], ["parcel", "DivideError"],
  ] as const;
  for (const [name, error] of cases) {
    const source = (name === "parcel" ? here + "/examples" : conformance) + "/" + name + ".jl";
    if (record) make(dir, name, source);
    const tape = new Recording(dir + "/" + name + ".crash");
    try {
      assert.equal(tape.header.source, read(source));
      tape.verify();
      const walk = new Walk(tape);
      assert.ok(walk.state.ending().startsWith("uncaught " + error));
      const expected = read(here + "/sessions/" + name + ".txt");
      const commands = Array.from(expected.matchAll(/^reopen> (.+)$/gm), m => m[1]!);
      assert.ok(commands.length > 0);
      assert.equal(session(walk, commands), expected);
      assert.throws(() => walk.command("goto " + (tape.header.moves + 1)), /Choose a move/);
      assert.equal(walk.command("goto 0").split("\n")[1], "  (no running frame)");
      if (name === "field_tuple") {
        walk.command("goto 1");
        assert.equal(walk.command("print t"), "t = #undef");
        assert.throws(() => walk.command("who t"), /No earlier write/);
        assert.equal(walk.move, 1);
      }
      if (name === "parcel") {
        walk.command("goto " + tape.header.moves);
        assert.equal(walk.command("print T"), "T = Int64");
        assert.match(walk.command("who T"), /bound on entry/);
        walk.command("goto " + tape.header.moves);
        walk.command("up");
        assert.throws(() => walk.command("print parcel.ledger.counts[4]"), /outside/);
        assert.match(walk.command("who parcel.ledger.counts[3]"), /book.counts\[3\] = remaining/);
        assert.equal(walk.command("print book.counts[3]"), "book.counts[3] = 12");
        assert.match(walk.command("who remaining"), /remaining = stock - orders/);
      }
      console.log(name + " matched");
    } finally { tape.close(); }
  }

  // A successful run, nonempty input, and a write that leaves an
  // identical value. Compare both source lines, across a page boundary.
  if (record) {
    writeFileSync(dir + "/Z", "Z", { flag: "wx" });
    make(dir, "input", here + "/examples/input.jl", ["--always", "--stdin", dir + "/Z", "--stride", "256"]);
  }
  const input = new Recording(dir + "/input.crash");
  try {
    input.verify();
    const walk = new Walk(input);
    assert.equal(walk.state.ending(), "returned 90");
    assert.equal(walk.command("log"), 'read 0 1 → "Z"');
    walk.command("back call");
    assert.equal(walk.command("print note.amount"), "note.amount = 90");
    assert.equal(walk.command("print note.values[3]"), "note.values[3] = 90");
    assert.match(walk.command("who cells[3]"), /> #\d+ keep  input.jl:7 /);
    assert.equal(walk.command("print alias[3]"), "alias[3] = 90");
    assert.match(walk.command("who alias[3]"), /> #\d+ keep  input.jl:6 /);
    assert.equal(walk.command("print cells[3]"), "cells[3] = 2");
    console.log("input and equal writes matched");
  } finally { input.close(); }

  // A Window stores a pointer and length. Neither is an array element.
  // Compare the inspection results separately from checkpoint equality.
  const file = dir + "/wrapped.crash";
  if (record) make(dir, "wrapped", here + "/examples/wrapped.jl", ["--always"]);
  else if (!existsSync(file)) {
    console.log("No wrapped.crash in this recording set. Skipped the wrapped array check.");
    return;
  }
  const wrapped = new Recording(file);
  try {
    wrapped.verify();
    const walk = new Walk(wrapped);
    assert.equal(walk.state.ending(), "returned (41, 41)");
    assert.match(walk.display(), /b = \[1, 41\]/);
    for (const name of ["a", "b"]) {
      walk.command("goto " + wrapped.header.moves);
      assert.equal(walk.command("print " + name + "[2]"), name + "[2] = 41");
      const writer = walk.command("who " + name + "[2]");
      assert.match(writer, /stored in move 1002\n/);
      assert.match(writer, />\s+5\s+a\[2\] = 41/);
      assert.equal(walk.move, 1001);
      assert.equal(walk.command("print b[2]"), "b[2] = 2");
    }
    console.log("wrapped array and backing store matched");
  } finally { wrapped.close(); }
}

if (import.meta.main) {
  const [flag, path] = Bun.argv.slice(2);
  if (flag && (!path || !["--keep", "--from"].includes(flag))) throw Error("play.ts [--keep DIR | --from DIR]");
  const dir = path ? resolve(path) : mkdtempSync(resolve(process.env.EVAL_WORK || tmpdir(), "sessions-"));
  try {
    if (flag === "--keep") mkdirSync(dir, { recursive: true });
    play(dir, flag !== "--from");
  } finally {
    if (!path) rmSync(dir, { recursive: true, force: true });
  }
}
