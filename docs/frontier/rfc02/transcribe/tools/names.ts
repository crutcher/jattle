// Writes src/names.rt from the definition's Names.antt: its enumerations, with their models. Run: bun tools/names.ts
import { readFileSync, writeFileSync } from "node:fs";
const here = import.meta.dir;
const lines = readFileSync(here + "/../../definition/src/Names.antt", "utf8").split("\n");
const KEYWORDS = new Set(["typeof", "box", "move", "type", "ref", "static", "abstract", "yield", "do", "final", "macro", "override", "priv", "try", "unsized", "virtual", "become", "in", "let", "loop", "match", "if", "else", "for", "while"]);
type Variant = { name: string; id: string; text: boolean };
const variants = (type: string): Variant[] => {
  const found: Variant[] = [];
  for (let i = lines.findIndex((l) => l.startsWith(`pub data ${type} `)) + 1; lines[i]?.startsWith("  "); i++) {
    const m = /^  ([A-Za-z_]\w*) : (List ℕ → )?(\S+)(  --.*)?$/.exec(lines[i]!);
    if (!m || m[3] !== type) throw new Error(`Names.antt:${i + 1}: ${lines[i]}`);
    const name = m[1]!;
    found.push({ name, id: KEYWORDS.has(name) ? name + "_" : name, text: m[2] !== undefined });
  }
  return found;
};
// `names`: also a function to the bytes of each name, and its contract
const body = (type: string, names?: string): string => {
  const all = variants(type);
  const model = `impl Model for ${type} {\n    ghost Value = { jnames.${type} };\n${all.map((v) => `    ghost ${v.id} = { jnames.${v.name} };`).join("\n")}\n}\n`;
  const texts = names === undefined ? "" : `\n/// \`${names}\`\npub fn ${names}(it: &${type}) -> &[u8]\n    ensures { result.now ≡ jnames.${names} it.now }\n{\n    match it {\n${all.map((v) => (v.text ? `        ${type}::${v.id}(text) => text,` : `        ${type}::${v.id} => b"${v.name}",`)).join("\n")}\n    }\n}\n`;
  const derive = all.some((v) => v.text) ? "Clone, Drop" : "Clone, Copy, Drop";
  return `#[derive(${derive})]\npub enum ${type} {\n${all.map((v) => `    ${v.id}${v.text ? "(Vec<u8>)" : ""},`).join("\n")}\n}\n\n${model}${texts}`;
};
writeFileSync(here + "/../src/names.rt", `//! Written by tools/names.ts from the definition's Names.antt.

use core::marker::Model;

ghost { use julia.Names as jnames };

${body("Builtin")}
${body("Intrinsic")}
${body("Foreign", "name_of")}`);
