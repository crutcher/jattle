// Print programs and the definition as core text, a batch at a time, and sort the text into one part that all share and one for each image.
import { appendFileSync, closeSync, existsSync, openSync, readFileSync, unlinkSync, writeFileSync } from "node:fs";

/** What `RunX.antt` says under the name `term` (`answer`, or `calls_3` if the image `X` has several programs). */
export type Program = { id: string; image: string; term: string };
export const rootOf = (p: Program) => "many.Run" + p.image + "." + p.term;

function split(file: string, folder: string, images: string[]) {
  const base = folder + "/shared.core", common = new Map<string, string>(), added: string[] = [];
  const pieces = new Map(images.map(x => [x, [] as string[]]));
  const owner = new Map(images.flatMap(x => [["Run" + x, x], [x + "Image", x]] as const));
  function add(block: string, fresh: boolean) {
    const key = block.split("\n", 1)[0]!.match(/^(?:\w+ )?"[^"]+"/)?.[0];
    if (!key) throw Error("Unexpected declaration " + block.slice(0, 100));
    const old = common.get(key);
    if (old !== undefined && old !== block) throw Error("Inconsistent declaration " + key);
    if (old === undefined && fresh) added.push(block);
    common.set(key, block);
  }
  const blocks = (path: string) => readFileSync(path, "utf8").trimEnd().split(/\n\n+/);
  if (existsSync(base)) for (const block of blocks(base)) add(block, false);
  for (const block of blocks(file)) {
    const module = block.match(/^"many\.([^".]+)\./)?.[1];
    if (module?.startsWith("Batch")) continue;
    const image = module && owner.get(module);
    if (image) pieces.get(image)!.push(block);
    else add(block, true);
  }
  if (added.length) appendFileSync(base, added.join("\n\n") + "\n\n");
  for (const [x, own] of pieces) writeFileSync(folder + "/" + x + ".core", own.join("\n\n") + "\n");
}

/** Print the roots of `programs` in one run of AnTT. One for all of them, as the definition is
 *  most of the work and most of the text. The project's Lib.antt has to name the module `batch`. Writes FOLDER/shared.core and FOLDER/IMAGE.core. */
export function print(antt: string, project: string, folder: string, programs: Program[], batch = "Batch", env = process.env) {
  const images = [...new Set(programs.map(p => p.image))], file = folder + "/print.tmp";
  writeFileSync(project + "/src/" + batch + ".antt", [
    "from Prim.Native.Nat use ℕ",
    ...images.map(x => "use many.Run" + x + " as M" + x),
    "abbrev pub all : " + programs.map(() => "ℕ").join(" × "),
    "all = (" + programs.map(p => "M" + p.image + "." + p.term + ".0").join(", ") + ")", ""
  ].join("\n"));
  const begin = performance.now(), out = openSync(file, "w");
  const p = Bun.spawnSync([antt, "print", "-j", "1", "--process-memory", "2GiB", "--standalone", "src/" + batch + ".antt", "all"],
    { cwd: project, env, stdout: out, stderr: "pipe", timeout: 600_000 });
  closeSync(out);
  try {
    if (!p.success) {      // `print` says only that something wasn't admitted, and `check` says what
      const check = Bun.spawnSync([antt, "check", "-j", "1", "--process-memory", "2GiB", "src/" + batch + ".antt"], { cwd: project, env, stdout: "pipe", stderr: "pipe", timeout: 600_000 });
      throw Error((!check.success && refusal(check.stdout.toString() + check.stderr.toString())) || refusal(p.stderr.toString()) || "antt print ended with " + (p.signalCode ?? p.exitCode));
    }
    const printed = performance.now();
    split(file, folder, images);
    return { print_ms: Math.round(printed - begin), split_ms: Math.round(performance.now() - printed) };
  } finally { unlinkSync(file); }
}

/** The first thing that AnTT refuses, in one line, and not what only depends on it. */
export function refusal(said: string) {
  const lines = said.split("\n"), own = lines.findIndex(l => /^\S+\.antt:\d+:\d+: (?!DependsOnUnadmitted|warning|note)/.test(l));
  const at = own >= 0 ? own : lines.findIndex(l => l && !/: (?:warning|note): |^\s/.test(l));
  return at < 0 ? "" : lines.slice(at, at + 4).map(l => l.trim()).join(" ").slice(0, 400);
}
