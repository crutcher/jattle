// Make images of Julia programs, with the exporters as they are: definition/tools/compare.py and yardstick/yardstick.py.
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { julia } from "./find";

export type Images = {
  folder: string;                   // with XImage.antt and RunX.antt
  names: Map<string, string>;       // what each id is
  left: [id: string, why: string][];// what has no image, and why
  rc1?: string;                     // a folder that says for each ID.json what the file wrote when rc1 ran it as it stands
};
/** The process groups that run now: one for each batch or exporter, so that nothing goes on without count.ts. */
export const groups = new Set<number>();
const stemOf = (path: string) => basename(path).replace(/\.(jl|in)$/, "");
const tools = resolve(import.meta.dir, "../definition/tools"), yardstick = resolve(import.meta.dir, "../yardstick/yardstick.py");

async function python(args: string[], env: Record<string, string>) {
  const p = Bun.spawn(["python3", ...args], { stdout: "pipe", stderr: "pipe", env: { ...process.env, JULIA: julia(), ...env }, detached: true });
  groups.add(p.pid);
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  const code = await p.exited;
  groups.delete(p.pid);
  if (code) throw Error(basename(args[0]!) + " " + args[1] + " ended with " + code + ": " + (err || out).trim().slice(-1200));
  return out;
}

// A file with t001(), t002(), ...: compare.py puts 20 in an image. It would go on to ask the checker about each. With `true` for AnTT
// it gets no answers, says so, and what it leaves is the export.
async function functions(file: string, work: string, env: Record<string, string>): Promise<Images> {
  const out = await python([(env.DEFINITION ? env.DEFINITION + "/tools" : tools) + "/compare.py", file, work], { ...env, ANTT: "true" });
  const stem = stemOf(file).split("_").map(w => w.slice(0, 1).toUpperCase() + w.slice(1).toLowerCase()).join("");
  const left = [...out.matchAll(/^left out: (.*)$/gm)].map(([, why]): [string, string] => [why!.match(/^[tx]\d+/) ? stem + "." + why!.match(/^\w+/)![0] : why!.split(":")[0]!, why!]);
  return { folder: work + "/project/src", names: new Map(), left };
}

// Whole scripts: yardstick.py lowers each as rc1 lowers a file, makes an image of it, and lets rc1 run the file itself
async function scripts(files: string[], work: string, env: Record<string, string>): Promise<Images> {
  mkdirSync(work + "/in", { recursive: true });
  const names = new Map<string, string>(), beside = resolve(files[0]!, "../../names.json");
  const known: Record<string, string> = existsSync(beside) ? JSON.parse(readFileSync(beside, "utf8")) : {};
  files.forEach((file, i) => {        // `yardstick.py collect` has named the .in files, and D is for examples of the documentation
    const id = file.endsWith(".in") ? stemOf(file) : "S" + String(i + 1).padStart(3, "0");
    names.set(id, known[id] ?? stemOf(file));
    copyFileSync(file, work + "/in/" + id + ".in");
  });
  writeFileSync(work + "/names.json", JSON.stringify(Object.fromEntries(names)));
  await python([yardstick, "export", work], env);
  await python([yardstick, "rc1", work], env);
  const left = [...names.keys()].flatMap((id): [string, string][] => {
    const said = readFileSync(work + "/logs/" + id + ".export", "utf8").split("\n")[0]!;
    return said.startsWith("OK") ? [] : [[id, said.replace(/^CANT /, "")]];
  });
  return { folder: work + "/project/src", names, left, rc1: work + "/rc1" };
}

/** `definition` is a folder with src/, and with tools/ if the images are to come from its own exporter. */
export async function images(paths: string[], work: string, definition: string | undefined, atOnce: number) {
  const env: Record<string, string> = { NPROC: String(atOnce), ...(definition && { DEFINITION: definition }) };
  const whole: string[] = [], made: Images[] = [], stems = new Set<string>();
  for (const path of paths.map(p => resolve(p))) {
    if (statSync(path).isDirectory()) {
      const inside = readdirSync(path).filter(f => /\.(jl|in)$/.test(f)).sort();
      if (!inside.length) throw Error("No .jl and no .in file in " + path);
      whole.push(...inside.map(f => path + "/" + f));
    } else if (/^(?:function )?[tx]\d+\(\)/m.test(readFileSync(path, "utf8"))) {
      if (stems.has(stemOf(path))) throw Error("Two files are called " + stemOf(path));
      stems.add(stemOf(path));
      made.push(await functions(path, work + "/" + stemOf(path), env));
    } else whole.push(path);
  }
  if (whole.length) made.push(await scripts(whole, work + "/scripts", env));
  return made;
}
