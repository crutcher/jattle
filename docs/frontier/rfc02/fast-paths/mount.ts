// Give standalone AnTT the module names Rattle gives the source files.
// Never rewrite a spec. Only the generated namespace and types need scaffolding.
import { declarations, types } from "./types.ts";
import { mkdirSync, readFileSync, writeFileSync, symlinkSync, readdirSync, statSync, existsSync } from "node:fs";
import { dirname, resolve } from "node:path";
const here = import.meta.dir, root = resolve(here, "../../../..");
const rattle = process.env.RATTLE ?? resolve(root, "../rattle");
const dir = resolve(process.argv[2]!);
const lib = resolve(rattle, "antt/lib"), logic = resolve(rattle, "rattle/logic");
const read = (file: string) => readFileSync(file, "utf8");
const mounts = {
  ...Object.fromEntries(Object.entries<string>(JSON.parse(read(logic + "/generated/antt-project.json")).mounts)
    .map(([name, path]) => [name, resolve(logic, "generated", path)])),
  std: lib, native: lib + "/native", text: lib + "/native-text",
  RattleIntegers: logic + "/semantics/integers", RattleIeee: logic + "/semantics/ieee",
  RattleGenerated: logic + "/generated",
  RattleSep: logic + "/sep",
};
function write(file: string, text: string) {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, text);
}
function project(name: string, where: string, extra = {}) {
  write(where + "/antt-project.json", JSON.stringify({
    name, mounts: { ...mounts, ...extra }, "native-extensions": ["nat", "char", "string"],
  }) + "\n");
}
const r = dir + "/Rattle", src = r + "/src/";
project("Rattle", r);
project("fast", dir, { Rattle: r, julia: resolve(here, "../definition") });
function link(file: string, to: string) {
  mkdirSync(dirname(to), { recursive: true });
  if (statSync(file).isFile()) symlinkSync(file, to);
  else for (const f of readdirSync(file)) link(file + "/" + f, to + "/" + f);
}
link(here + "/src", dir + "/src");
function mods(path: string, names: string) {
  write(src + path + ".antt", names.split(" ").map(n => "pub mod " + n + "\n").join(""));
}
link(resolve(dir, "../MethodsImage.antt"), dir + "/src/MethodsImage.antt");
link(resolve(dir, "../DigitsImage.antt"), dir + "/src/DigitsImage.antt");

// A crate's specs live in place. Only the namespace above the imported
// files is needed for core, std and eval. Their crate roots import much more.
const crates = ["rattle/facts", "rattle/show", "math/nat", "util/utf8", "util/unicode",
  ...["base", "lexer", "syntax", "types", "ir", "dispatch", "eval"].map(c => "verne/" + c)];
mods("Lib", "core std " + crates.map(c => c.split("/")[1]).join(" "));
function namespace(name: string, base: string, children: string) {
  mods(name + "/specs", children);
  for (const c of children.split(" ")) {
    const path = base + "/specs/" + c;
    link(path + ".antt", src + name + "/specs/" + c + ".antt");
    if (existsSync(path)) link(path, src + name + "/specs/" + c);
  }
}
mods("core", "specs");
mods("std", "specs");
namespace("core", rattle + "/rattle/library/core", "Numbers Lemmas Sequences Unsafe");
namespace("std", rattle + "/rattle/library/std", "System");
for (const path of crates) {
  const name = path.split("/")[1]!, base = root + "/crates/" + path;
  const items = types[name];
  mods(name, items ? "types specs" : "specs");
  if (items) write(src + name + "/types.antt", declarations(name, base, items));
  if (name === "eval") namespace(name, base, "Builtins BaseMethods Candidates Closest Ambiguity Ops Text Chars Classes");
  else {
    link(base + "/specs", src + name + "/specs");
    if (existsSync(base + "/lemmas")) link(base + "/lemmas", src + name + "/specs/Lemmas");
  }
}
