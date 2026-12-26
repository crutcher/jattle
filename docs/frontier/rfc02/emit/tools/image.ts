// Read the method events of the same export that the stackless proofs import.
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

export const root = resolve(import.meta.dir, "..");
export function read(path: string) {
  return readFileSync(resolve(root, path), "utf8");
}
const image = read("../stackless/basis/src/ProgramsImage.antt");
const machine = read("../stackless/src/data.rt");
const bindings = read("../stackless/basis/src/Dispatch.antt");
const functions = new Map([...image.matchAll(/^typeof⟨(.+?)⟩ = named (\d+) empty$/gm)]
  .map(m => [m[1]!, Number(m[2])]));
const words = new Map([...machine.matchAll(/ghost (\w+) = \{ B.fn (\d+) \};/g)]
  .map(m => [Number(m[2]), m[1]!]));

export function globalWord(name: string) {
  const id = functions.get(name);
  const tag = id && (words.get(id) ?? (["length", "<="].includes(name) ? "Func" : undefined));
  if (!tag) throw Error(`no Word for global ${name}`);
  return { id, tag };
}

export type Body = {
  name: string; home: number; decl: string; event: number; slots: number; arity: number;
  code: string[]; method?: string; tag?: string; vector: boolean;
};
const blocks = new Map(image.split("\n\n").map(block => {
  const decl = /^([^\s]+) = record \{/m.exec(block)?.[1];
  return [decl, block] as const;
}));
export const bodies: Body[] = [];
const events = [...image.matchAll(/^  adds (\S+?),? +-- (\d+)$/gm)];
export const world = Number(events.at(-1)![2]) + 1;
for (const [, decl, index] of events) {
  const text = blocks.get(decl);
  if (!text?.includes("body = some")) continue;
  const [, name, home] = /name = '([^']+)'; home = (\d+);/.exec(text)!;
  const slots = text.match(/slots = \[([^\]]*)\]/)?.[1]?.match(/'[^']*'/g)?.length ?? 0;
  const code = [...text.slice(text.indexOf("code = ["), text.indexOf("lines = ["))
    .matchAll(/^      (.*?),?  -- (\d+)$/gm)].map(m => m[1]!);
  const method = new RegExp(`^(\\w+) = template false ${index} `, "m").exec(bindings)?.[1];
  const tag = method && new RegExp(`ghost (\\w+) = \\{ M\\.${method} \\};`).exec(machine)?.[1];
  const vector = /sig = .*typ \(named Array′ \(more \(typ Int64\) \(more \(bits Int64 1\) empty\)\)\)/.test(text);
  bodies.push({ name: name!, home: Number(home), decl: decl!, event: Number(index), slots, code, vector,
    arity: Number(/nargs = (\d+)/.exec(text)?.[1]) - 1, method, tag });
}

export function select(name: string) {
  const found = bodies.filter(b => b.name === name && b.home === 2);
  if (found.length !== 1) throw Error(`${name}: expected one method in Main, got ${found.length}`);
  return found[0]!;
}

// A supplied Julia function must lower to this method in the image. This
// comparison checks the source link. The proofs start at the exported body.
export function compare(methods: Pick<Body, "name" | "arity" | "slots" | "code" | "vector">[], source: string) {
  const result = Bun.spawnSync([process.env.JULIA || process.env.HOME + "/.local/opt/julia-1.14.0-rc1/bin/julia", "-O1", "--startup-file=no", "--threads=1",
    resolve(root, "tools/lower.jl"), source, ...methods.map(m => `${m.name}/${m.vector ? "vector" : m.arity}`)]);
  if (!result.success) throw Error(result.stderr.toString());
  const actual = result.stdout.toString().trimEnd().split("\n");
  const expected = methods.flatMap(m => [`${m.name} ${m.slots}`, ...m.code]);
  const mismatch = expected.findIndex((s, i) => s !== actual[i]);
  const i = mismatch < 0 ? expected.length : mismatch;
  if (expected.length !== actual.length || mismatch >= 0)
    throw Error(`Julia lowering differs from this image at row ${i + 1}. Expected ${expected[i]}, got ${actual[i]}`);
}
