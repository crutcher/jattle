// Compare exact output with each switch alone and each switch omitted.
// Usage: bun check.ts PACK BINARY
import { marks } from "./pack";
const [file, binary] = process.argv.slice(2);
if (!file || !binary) throw Error("Pass the packed file and executable");
function evaluate(disable: number) {
  const p = Bun.spawnSync(["timeout","1200", binary, file, "--disable="+disable]);
  if (!p.success) throw Error("evaluation failed " + p.stderr.toString().slice(-500));
  const lines = p.stdout.toString().trimEnd().split("\n");
  if (!lines.pop()?.startsWith("T ")) throw Error("missing timing");
  return lines.join("\n");
}
const plain = evaluate(0xffffffff);
function check(mask: number, label: string) {
  if (evaluate(mask) !== plain) throw Error("different answer " + label);
  console.log("match", label);
}
check(0,"all");
for (const [i, name] of [...marks.keys()].entries()) {
  check((~(1 << i)) >>> 0,"only " + name);
  check(1 << i,"without " + name);
}
