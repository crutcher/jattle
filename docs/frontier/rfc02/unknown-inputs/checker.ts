import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { imageName, mod, specialize } from "./input";
import { fail, parse, type T } from "./terms";

const here = import.meta.dir, src = here + "/src/", file = src + mod + ".antt";
const antt = process.env.ANTT ?? process.env.HOME + "/.local/share/rattle-toolchains/3237c149/antt";
const uses = (body: string) => { const has = (n: string) => new RegExp(`(^|[\\s(\\[])${n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}($|[\\s)\\],.])`, "m").test(body);
  const all: [string, string[]][] = [
    ["Prim.Native.Nat", ["bit_and", "bit_or", "bit_xor", "suc", "zero", "ℕ"]], ["Prim.Native.Nat", ["◌%◌", "◌*◌", "◌+◌", "◌-◌", "◌/◌", "◌^◌"]], ["native.Bool", ["eqb", "leb", "ltb"]], ["std.Bool", ["Bool", "cond", "false", "true"]],
    ["std.List", ["List", "[]", "◌∷◌"]], ["std.Option", ["Option", "none", "some"]], ["std.Path", ["ap", "refl", "◌∙◌", "◌≡◌"]], ["julia.Bits", ["lifted"]],
    ["julia.Calls", ["Next"]], ["julia.State", ["Ref", "Obj", "Map", "more", "typ", "ref", "Cell", "Frame", "State", "Val", "bits", "empty", "named", "struct"]], ["julia.Verbs", ["Do"]], ["unknown.Common", ["add", "at_most", "fn", "i", "less", "moved", "sub"]],
    [`unknown.${imageName}`, ["image"]], ["unknown.Flat", ["Back_in", "Back"]], ["unknown.Local", ["body_of_in", "calls_in", "got_back_in", "state_at_in", "task_of", "with_heap", "Cells", "Rest", "body_of", "calls", "cells", "got_back", "rest_of", "state_at", "vals_of"]],
    ["unknown.Scan", ["Mark", "scan", "assume_name"]],
    ["julia.Maps", ["get"]], ["julia.Lists", ["len", "set", "upto"]],
    ["unknown.Objects", ["Loc", "Holds", "Extra", "replaced", "fresh", "grown", "object", "initial", "updated", "write", "allocated", "first"]],
    ["unknown.Memories", ["element_at"]], ["unknown.Vector", ["vector_at"]],
    ["unknown.Paths", ["Throws", "Runs", "step", "finish", "choose", "empty_case"]],
    ["unknown.Arrays", ["Vec", "Has", "Tracks", "Link", "source", "size_is", "mem_is", "tuple", "get_word", "set_word", "point", "fetch", "save", "storing", "bounds_error"]],
    ["unknown.Reads", ["after_test", "after_read", "reading", "todo", "after_value", "doing"]]];
  const m = new Map<string, string[]>();
  for (const [from, names] of all) for (const n of names) { const op = /^◌(.*)◌$/.exec(n); if (n === "[]" || n === "◌∷◌" ? body.includes("[") : op ? body.includes(` ${op[1]} `) : has(n)) m.set(from, [...(m.get(from) ?? []), n]); }
  return [...m].map(([from, ns]) => `from ${from} use ${ns.join(", ")}`).join("\n"); };

function source(body: string) {
  const b = specialize(body);
  return uses(b) + "\n\n" + b;
}

const lib = src + "Lib.antt";
const before = readFileSync(lib, "utf8");
const old = Bun.file(file);
const previous = await old.exists() ? readFileSync(file, "utf8") : undefined;
const banner = "-- Written by flatten.ts";
if (previous && !previous.startsWith(banner)) fail("the output module is handwritten");

function run(...command: string[]): string {
  const p = Bun.spawnSync(["nice", "-n", "19", antt, ...command], { cwd: here });
  if (p.exitCode !== 0) fail(`${command.join(" ")}\n${p.stderr.toString().slice(0, 1450)}${p.stdout.toString().slice(0, 450)}`);
  return p.stdout.toString();
}

export let questions = 0;
export function query(body: string): [number, T] {
  writeFileSync(file, source(body));
  const result = run("nf", file, "question").trim().replace(/^λ [^.]*\. /, "");
  const pair = /^\((\d+), ([\s\S]*)\)$/.exec(result);
  if (!pair) fail("scan stuck: " + result.slice(0, 260));
  if (process.env.TRACE) console.error(result.slice(0, 300));
  questions++;
  return [+pair[1]!, parse(pair[2]!)];
}

// Probe in the destination module, then check the real proof. On a refusal
// put both the old module and the module index back as they were.
export function generate(build: () => string) {
  const add = !before.includes(`pub mod ${mod}\n`);
  if (add) writeFileSync(lib, before + `pub mod ${mod}\n`);
  try {
    const body = build();
    writeFileSync(file, banner + " from the lowered code and the definition's own runs. No line is by hand.\n" + source(body));
    run("check", "-j", "2", "--process-memory", "4GiB", file);
  } catch (e) {
    if (previous === undefined) rmSync(file, { force: true });
    else writeFileSync(file, previous);
    if (add) writeFileSync(lib, before);
    throw e;
  }
}
