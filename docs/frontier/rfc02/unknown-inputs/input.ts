import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { parseArgs } from "node:util";
import { jobs, type Job } from "./catalog";
import { fail, parse, type T, shape } from "./terms";

const { values, positionals } = parseArgs({
  args: process.argv.slice(2), allowPositionals: true,
  options: { image: { type: "string" }, source: { type: "string" }, line: { type: "string" } },
});
export const fun = positionals[0]!;
export const job: Job = Object.hasOwn(jobs, fun) && !values.image && !values.source
  ? jobs[fun]! : { module: positionals[1]! };
export const mod = positionals[1] ?? job.module;
if (!fun || positionals.length > 2 || !mod || !/^[A-Z]\w*$/.test(mod))
  fail("use bun flatten.ts FUNCTION [Module] [--image ImageModule] [--source FILE.jl] [--line N]");
export const imageName = basename(values.image ?? job.image ?? "ProgramsImage", ".antt");
if (!/^[A-Z]\w*$/.test(imageName) || imageName === mod) fail("choose an image module in src distinct from the output");
export const image = readFileSync(`${import.meta.dir}/src/${imageName}.antt`, "utf8");
const file = basename(values.source ?? job.source ?? "programs.jl");
const source = file.replaceAll(".", "·").replaceAll(" ", "_");
function select(line?: string | number) {
  const prefix = fun + "‹" + source + ":" + (line ? line + "›" : "");
  const methods = image.split("\n\n").flatMap(d => {
    const start = d.indexOf("\n" + prefix);
    return start < 0 || !d.includes("body = some") ? [] : [d.slice(start + 1)];
  });
  if (methods.length !== 1) fail(`expected one body for ${fun} in ${file}, found ${methods.length} in ${imageName}. Select a method with --line`);
  return methods[0]!;
}
const entry = select(values.line ?? job.line);
const text = job.loopLine ? select(job.loopLine) : entry;
export function id(name: string) {
  const n = Number(image.split("\n").find(l => l.startsWith(`typeof⟨${name}⟩ = named `))?.split(" ")[3]);
  if (!Number.isSafeInteger(n)) fail(`no function ${name} in ${imageName}`);
  return n;
}
export const number = id(fun);
const decl = text.split(" ")[0];
const event = Number(image.split("\n").find(l => l.startsWith(`  adds ${decl},`))?.split("-- ")[1]);
export const method = Number.isSafeInteger(event) ? `method_at image ${event}` : `body_of ${number}`;
export const specialized = /statics = \[ [^,\]]+ \]/.test(text);

// Keep the short names in the original examples. Never edit a shared import to switch images.
export function specialize(body: string): string {
  if (imageName !== "BaseImage" && (job.cuts || job.calls))
    return body.replace(/\b(launch|delivered|Callee|Returns|through|resumed)\b/g, "$1_in image");
  return imageName === "ProgramsImage" ? body :
    body.replace(/\b(calls|got_back|state_at|body_of|Back|start)\b/g, "$1_in image");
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
const sig = unbind(parse(/sig = ([^;]+);/.exec(entry)![1]!));
let tail = sig.args[1]!.args[1]!;
const names = new Set<string>();
export const args: Argument[] = [];
while (tail.op === "more") {
  const arg = unbind(tail.args[0]!.args[0]!);
  const stem = label(args.length + 1);
  const name = names.has(stem + "0") ? stem + (args.length + 1) + "0" : stem + "0";
  names.add(name);
  const sequence = /^union\(Tuple,every\((#s[0-9]+#[0-9]+),named\(AbstractArray′,more\(typ\(var\(\1\)\),more\(bits\(Int64,1\),empty\)\)\)\)\)$/.test(shape(arg));
  if ((sequence || arg.op === "Any") && job.types?.[args.length] === "Vector{Int}") args.push({ kind: "vec", name });
  else if (["Int64", "Any", "Integer", "var"].includes(arg.op) || shape(arg) === "union(Int128,union(Int64,union(UInt128,UInt64)))") args.push({ kind: "word", name });
  else if (["AbstractVector", "Vector", "Vector⟨Int64⟩", "named(Array′,more(typ(Int64),more(bits(Int64,1),empty)))", "named(Array′,more(typ(var(T)),more(bits(Int64,1),empty)))",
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
if (!code.length || args.length + 1 !== +/nargs = (\d+)/.exec(entry)![1]!) fail("cannot read method code or signature");
if (job.types) {
  const actual = args.map(a => a.kind === "vec" ? "Vector{Int}" : a.kind === "word" ? "Int" : a.ty);
  if (actual.join(",") !== job.types.join(",")) fail(`the selected signature specializes to (${actual.join(", ")})`);
}
