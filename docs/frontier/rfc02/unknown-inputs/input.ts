// Both names belong to the exporter. A single image can have methods from many .jl files.
import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { parseArgs } from "node:util";
import { fail, parse, type T, shape } from "./terms";

const { values, positionals } = parseArgs({
  args: process.argv.slice(2), allowPositionals: true,
  options: { image: { type: "string", default: "ProgramsImage" }, source: { type: "string", default: "programs.jl" } },
});
export const [fun, mod] = positionals as [string, string];
if (positionals.length !== 2 || !/^[A-Z]\w*$/.test(mod))
  fail("bun flatten.ts FUNCTION Module [--image ImageModule] [--source FILE.jl]");
export const imageName = basename(values.image!, ".antt");
if (!/^[A-Z]\w*$/.test(imageName) || imageName === mod) fail("choose an image module in src distinct from the output");
const image = readFileSync(`${import.meta.dir}/src/${imageName}.antt`, "utf8");
const source = basename(values.source!).replaceAll(".", "·").replaceAll(" ", "_");
const methods = image.split("\n\n").map(d => d.slice(d.indexOf("\n" + fun + "‹") + 1))
  .filter(d => d.startsWith(`${fun}‹${source}:`));
if (methods.length !== 1) fail(`expected one method of ${fun} in ${values.source}, found ${methods.length} in ${imageName}`);
const text = methods[0]!;
export const number = Number(image.split("\n").find(l => l.startsWith(`typeof⟨${fun}⟩ = named `))?.split(" ")[3]);
if (!Number.isSafeInteger(number)) fail(`no function ${fun} in ${imageName}`);

// Keep the short names in the original examples. Never edit a shared import to switch images.
export function specialize(body: string): string {
  return imageName === "ProgramsImage" ? body :
    body.replace(/\b(calls|got_back|state_at|body_of|Back)\b/g, "$1_in image");
}

// The exported method signature, never the spelling of a slot or a function,
// determines each initial value. The supported concrete instance of T is Int64.
type Argument = { kind: "word" | "vec"; name: string } | { kind: "box"; name: string; ty: string };
const slots = /slots = \[([\s\S]*?)\]/.exec(text)![1]!.match(/'[^']*'/g)!.map(s => s.slice(1, -1));
export const label = (n: number) => /^[A-Za-z]\w*$/.test(slots[n]!) && !/^(num_|ssa)/.test(slots[n]!) ? slots[n]! : "x";
export const code = [...text.slice(text.indexOf("code = ["), text.indexOf("lines = [")).matchAll(/^      (.*?),?  -- \d+$/gm)].map(m => m[1]!);
export const heads = [...new Set(code.flatMap((s, n) => {
  const to = /^goto(?:ifnot .*)? (\d+)$/.exec(s);
  return to && +to[1]! <= n + 1 ? [+to[1]!] : [];
}))];
// SSA references which cross a loop head. The proof will check sufficiency.
export const keep = [...new Set(heads.flatMap(pc => code.slice(pc - 1).flatMap(s =>
  [...s.matchAll(/\bssa (\d+)/g)].map(m => +m[1]!).filter(k => k < pc))))];

function unbind(t: T): T { return t.op === "every" ? unbind(t.args[1]!) : t; }
const sig = unbind(parse(/sig = ([^;]+);/.exec(text)![1]!));
let tail = sig.args[1]!.args[1]!;
const names = new Set<string>();
export const args: Argument[] = [];
while (tail.op === "more") {
  const arg = unbind(tail.args[0]!.args[0]!);
  const stem = label(args.length + 1);
  const name = names.has(stem + "0") ? stem + (args.length + 1) + "0" : stem + "0";
  names.add(name);
  if (["Int64", "Any", "var"].includes(arg.op)) args.push({ kind: "word", name });
  else if (["Vector⟨Int64⟩", "named(Array′,more(typ(Int64),more(bits(Int64,1),empty)))",
            "named(AbstractArray′,more(typ(var(T)),more(typ(var(N)),empty)))"].includes(shape(arg).replace(/#\d+/g, "")))
    args.push({ kind: "vec", name });
  else {
    const id = image.split("\n").find(l => l.startsWith(`${arg.op} = named `))?.split(" ")[3];
    const decl = image.split("\n").find(l => l.includes(`-- ${id} ${arg.op}`));
    if (!id || !decl?.includes("types = [ Int64 ]") || !decl.includes("kind = mutable 1")) fail(`argument type ${shape(arg)}`);
    args.push({ kind: "box", name, ty: `(named ${id} empty)` });
  }
  tail = tail.args[1]!;
}
if (!code.length || args.length + 1 !== +/nargs = (\d+)/.exec(text)![1]!) fail("cannot read method code or signature");
