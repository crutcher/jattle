// Compare the printed integer, including its sign, with a fresh rc1 run.
// The reference is separate from the exporter and is never an input to lower().
import { strict as assert } from "node:assert";
import { join } from "node:path";
import { lower, pack } from "./lower";
import { build, classify, run } from "./count";

const source = await Bun.file(join(import.meta.dir, "../unknown-inputs/src/ProgramsImage.antt")).text();
if (!Bun.argv.includes("--no-build")) build();
const cases = [
  "f 5", "f -5", "f 0", "f 9223372036854775807", "f -9223372036854775808",
  "s 0", "s 3", "s 50", "gcds 12 18", "gcds 19 19", "gcds 240 46",
  "sref 3", "sref 50", "sfield -1", "sfield 50", "pairs 4", "twice 4",
  "t004", "t005", "t006", "t007", "t012", "t013", "t014", "t015"
];
const exprs = cases.map(c => {
  const [name, ...args] = c.split(" ");
  return "println(" + name + "(" + args.join(",") + "))";
});
const julia = process.env.JULIA ?? join(process.env.HOME!, ".local/opt/julia-1.14.0-rc1/bin/julia");
const reference = Bun.spawnSync(["nice", "-n", "19", julia, "-O1", "--startup-file=no", "--threads=1",
  "-e", ['include("../unknown-inputs/programs.jl")', ...exprs].join("\n")], { cwd: import.meta.dir });
if (!reference.success) throw Error(reference.stderr.toString());
const wants = reference.stdout.toString().trim().split("\n");
assert.equal(wants.length, cases.length);
for (const [i, c] of cases.entries()) {
  const [name, ...args] = c.split(" ");
  const { bytes } = lower(source, name!, args.map(BigInt));
  const r = run(bytes, 10000);
  assert.equal(r.reason, "over", c);
  assert.equal(r.result, wants[i], c);
  console.log(c, r.result, r.moves);
}
const out = lower(source, "t016", []);
const refused = run(out.bytes, 10000);
assert.equal(refused.reason, "not-covered");
assert.equal(out.methods[refused.index]?.name, "at_index");
assert.match(out.methods[refused.index]!.ops[refused.pc - 1]!, /object 37 /);
const bounded = run(lower(source, "gcds", [12n, 18n]).bytes, 20);
assert.equal(bounded.reason, "budget");
assert.equal(bounded.moves, 20);
console.log(cases.length, "agree with rc1, bad subscript refused, move limit respected");
const wrongProfile = run(lower(source, "s", [1n, 2n]).bytes, 20);
assert.equal(wrongProfile.reason, "not-covered");
assert.equal(wrongProfile.moves, 0);
const through = "eval (call [ global 1 'getproperty', ssa 1, lit (sym 'isidentifier') ])";
assert.equal(classify(through, []), "call getproperty");
assert.equal(classify("eval (call [ ssa 2, lit (sym 'x') ])", ["skip", through]), "call property isidentifier");

// Both memory length and a Ref read reach a first field in the model.
// Keep the source distinctions even for an unexpected receiver.
for (const [create, read] of [[49, 48], [36, 50], [33, 50], [49, 34]] as const) {
  const wrongKind = pack([[0, 1], [16], [create], [24], [18, 1], [read], [24], [18, 2], [28], [32]]);
  const r = run(wrongKind, 10);
  assert.equal(r.reason, "not-covered");
  assert.equal(r.moves, 2);
}
