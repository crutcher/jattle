// Carry just the context of the statements in the exported methods.
// Opening needs no installation of Julia and consults no source paths.
import { readFileSync } from "node:fs";
import { dirname, resolve, sep } from "node:path";
import { julia } from "../evaluator/find";
import type { Graph } from "./graph";

export type Snippets = Record<string, Record<number, string>>;

export function excerpts(g: Graph): Snippets {
  const base = resolve(dirname(julia()), "../share/julia/base");
  const files = new Map<string, string[]>();
  const result: Snippets = Object.create(null);
  const state = g.get(g.roots[0]!, "state");
  for (const event of g.items(g.get(g.get(state, "defs"), "events"))) {
    if (g.tag(event) !== "adds") continue;
    const maybe = g.get(g.get(event, 0), "body");
    if (g.tag(maybe) === "none") continue;
    const body = g.get(maybe, 0), file = g.text(g.get(body, "file"));
    if (file === "input.jl") continue;
    if (!files.has(file)) {
      let path = resolve(base, file);
      if (file === "Prelude.jl") path = resolve(import.meta.dir, "../definition/prelude/Prelude.jl");
      else if (!path.startsWith(base + sep)) continue;
      try { files.set(file, readFileSync(path, "utf8").split("\n")); }
      catch { files.set(file, []); }
    }
    const lines = files.get(file)!;
    for (const l of g.items(g.get(body, "lines"))) {
      const n = g.num(l);
      if (!n || lines[n-1] === undefined) continue;
      const values = result[file] ??= {};
      for (let i = Math.max(1, n-1); i <= Math.min(lines.length, n+1); i++) values[i] = lines[i-1]!;
    }
  }
  return result;
}
