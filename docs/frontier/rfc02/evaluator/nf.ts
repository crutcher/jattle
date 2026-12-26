/** Check the entire Report against the checker's normal form.
 *  Imported by the runner. Run alone with bun nf.ts PROJECT [ID ...].
 */
import { byteList, report, showEnding, type Value } from "./answer";
import { antt } from "./find";

export const ids = ["C006", "C053", "C088", "C117", "C123", "U004", "D0385", "U020", "C166", "U021"];

export function normalize(project: string, id: string): string {
  const p = Bun.spawnSync([antt(), "nf", "--whole", "--process-memory", "2500MiB", "-j", "1",
    "src/Run" + id + ".antt", "answer"], { cwd: project, stdout: "pipe", stderr: "pipe" });
  if (!p.success) throw Error("antt nf failed for " + id + "\n" + p.stderr.toString().slice(-1000));
  return p.stdout.toString();
}

// nf omits the module path on names imported into the runner. Match each
// such name at its own position. Keep parentheses and compare byte lists as
// naturals so malformed UTF-8 cannot make different answers look the same.
export function compare(nf: string, value: Value): true {
  const { code, left, end, out, err } = report(value);
  const actual = "(" + code + ", " + left + ", std.Option." + showEnding(end, true)
    + ", " + byteList(out) + ", " + byteList(err) + ")";
  const tokens = (s: string) => s.match(/[(),]|[^(),\s]+/gu) ?? [];
  const got = tokens(actual), want = tokens(nf);
  for (let i = 0; i < Math.max(got.length, want.length); i++) {
    const a = got[i], b = want[i];
    if (a === b || (a && b && /^(julia\.(?:State|Names)|std\.Option)\./.test(a) && a.split(".").at(-1) === b)) continue;
    throw Error("nf token " + i + " expected " + (b ?? "<end>") + ", got " + (a ?? "<end>"));
  }
  return true;
}

if (import.meta.main) {
  const [project, ...selected] = process.argv.slice(2);
  if (!project) throw Error("Usage: bun nf.ts PROJECT [ID ...]");
  for (const id of selected.length ? selected : ids) console.log(id, normalize(project, id).trim());
}
