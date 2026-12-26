// A certificate for a quiet prefix. Print the complete selected State
// from the graph itself, including every declaration and heap cell.
// Nothing on the right of the equality is computed by running Julia.
import { appendFileSync, writeFileSync } from "node:fs";
import { antt } from "../evaluator/find";
import { Recording, command } from "./file";
import type { Graph, Term } from "./graph";

function literal(g: Graph, p: Term): string {
  const name = g.name(p);
  if (name === "ℕ") return g.nat(p).toString();
  if (name === "std.List.Defs.[]") return "[]";
  if (name === "std.List.Defs.◌∷◌") return "[ " + g.list(p).map(x => literal(g,x)).join(", ") + " ]";
  const parts = Array.from({ length: g.arity(p) }, (_, i) => literal(g, g.get(p,i)));
  if (name.startsWith("#record:0,")) return "(" + parts.join(", ") + ")";
  if (name.startsWith("#record:")) return "record { " +
    g.fields(p).map((k,i) => k + " = " + parts[i] + ";").join(" ") + " }";
  const ctor = name.replace(/^julia\.State\./, "S.").replace(/^julia\.Names\./, "N.")
    .replace(/^std\.Bool\./, "B.").replace(/^std\.Option\./, "");
  if (!/^(?:some|none|[SNB]\.[\w']+)$/.test(ctor)) throw Error("Unexpected name in state " + name);
  return parts.length ? "(" + [ctor, ...parts].join(" ") + ")" : ctor;
}

export function prove(tape: Recording, move: number) {
  const [g, root] = tape.at(move);
  if (g.num(g.get(root, "seen"))) throw Error("Choose a point before the first host reply");
  const file = tape.dir + "/src/Moment.antt";
  const term = literal(g, g.get(root, "state"));
  writeFileSync(file, `from std.List use [], ◌∷◌
from std.Option use some, none
from std.Path use refl, ◌≡◌
use std.Bool as B
use julia.State as S
use julia.Names as N
from julia.Driven use drive
from film.Claim use host
from film.Flight use J, first

abbrev pub opened : S.State
opened = ${term}

pub exact : drive J host ${move} ([], first) ≡ ([], opened)
exact = refl
`);
  appendFileSync(tape.dir + "/src/Lib.antt", "pub mod Moment\n");
  const result = command(tape.dir, [antt(), "check", "--no-cache", "-j", "2", "--process-memory", "4GiB", "src"], Buffer.alloc(0), true);
  console.log(result.toString().split("\n").filter(l => l.startsWith("src/Moment.antt:")).join("\n"));
  console.log("Checked " + Buffer.byteLength(term) + " bytes of literal state at move " + move);
}

if (import.meta.main) {
  const [file,n,keep] = Bun.argv.slice(2);
  if (!file || !n) throw Error("prove.ts CRASH MOVE");
  const tape = new Recording(file);
  try { prove(tape, Number(n)); } finally {
    if (keep === "--keep") console.log("AnTT project in " + tape.dir);
    else tape.close();
  }
}
