// A position is a move number plus a selected frame. No command
// mutates a recorded value or re-runs a Julia expression.
import type { Recording } from "./file";
import { position, State, taskStack, type Target } from "./state";
import type { Graph, Term } from "./graph";

const help = [
  "up / down                 select caller / callee",
  "back / next [line|call|move]   earlier / later source line, frame change or single move",
  "goto N                    after N moves, including 0",
  "print x.y[3]              inspect a slot, field or element (one-based)",
  "who x.y[3]                before the last write, following aliases",
  "stack / log / help / quit",
].join("\n");


type Arrival = { move: number, level: number, action: string };

function written(g: Graph, before: Term, after: Term, target: Target, move: number): Arrival | undefined {
  if ("ref" in target) {
    for (const event of g.items(g.get(after, "changed"))) {
      if (g.ref(g.get(event, 0)) !== target.ref) continue;
      const made = g.tag(event) === "makes";
      if (!made && g.num(g.get(event,1)) !== target.index) continue;
      const { frames } = taskStack(g, g.get(before, "state"));
      // Select the calling source line. The inner frames and exact
      // pre-store state stay visible, including the primitive's caller.
      const level = Math.max(0, frames.findIndex(f => position(g, f).file === "input.jl"));
      return { move, level, action: made ? "allocated" : "stored" };
    }
    return;
  }
  // Index activations from the bottom, separately for each task.
  // A slot is born on entry. A return may assign in a waiting caller.
  const old = taskStack(g, g.get(before,"state"), target.task);
  if (old.current !== target.task) return;
  const now = taskStack(g, g.get(after,"state"), target.task);
  const i = old.frames.length - target.height, j = now.frames.length - target.height;
  if (j < 0) return;
  if (i < 0) {
    // Calls.frame_of pads slots after the arguments with none. Stop
    // here even if an earlier call occupied this very same depth.
    if (!target.static) {
      const cell = g.list(g.get(now.frames[j]!, "slots"))[target.slot]!;
      if (g.tag(cell) === "none") throw Error("No earlier write in this activation");
    }
    return { move, level: 0, action: "bound on entry" };
  }
  if (target.static) return;
  const f = old.frames[i]!, next = now.frames[j]!;
  if (g.get(f, "slots") === g.get(next, "slots")) return;
  const code = g.get(g.get(f, "body"), "code");
  const stmt = g.list(code)[g.num(g.get(f, "pc")) - 1];
  if (!stmt || !["assign", "newvar"].includes(g.tag(stmt)) || g.num(g.get(stmt, 0)) !== target.slot + 1) return;
  return { move, level: i, action: g.tag(stmt) === "assign" ? "assigned" : "cleared" };
}

export class Walk {
  move: number;
  level = 0;
  private script: string[];
  constructor(readonly tape: Recording) {
    this.move = tape.header.moves;
    this.script = tape.header.source.split("\n");
  }

  private source(file: string, line: number) {
    const at = (i: number) => file === "input.jl" ? this.script[i-1] : this.tape.header.snippets?.[file]?.[i];
    if (!line || at(line) === undefined) return ["  (source unavailable)"];
    const text = [];
    for (let i = Math.max(1, line-1); i <= line+1; i++) {
      const s = at(i);
      if (s !== undefined) text.push(("  " + (i === line ? ">" : " ") + String(i).padStart(4) + "  " + s).trimEnd());
    }
    return text;
  }

  get state() { return new State(...this.tape.at(this.move)); }

  display() {
    const { name, moves } = this.tape.header, s = this.state;
    const end = s.ending() || (this.move === moves ? this.tape.header.ending : "");
    const out = [`Move ${this.move}/${moves}` + (end ? "  " + end : "")];
    if (!s.frames.length) out.push("  (no running frame)");
    for (const [i, f] of s.frames.entries()) {
      const p = position(s.g, f), own = p.file === "input.jl";
      const fn = own && p.name === "t000" ? "<script>" : p.name;
      const file = own ? name : p.file;
      const selected = i === this.level;
      out.push(`${selected ? ">" : " "} #${i} ${fn}  ${file}:${p.line || "?"}  pc ${p.pc}`);
      if (!selected) continue;
      const locals = s.slots(f).filter(x => x.name !== "#self#").map(x => x.label + " = " + s.show(x.value));
      if (locals.length) out.push("    " + locals.join("   "));
      out.push(...this.source(p.file, p.line));
    }
    return out.join("\n");
  }

  private go(move: number, level = 0) {
    this.tape.at(move);
    this.move = move;
    this.level = level;
    return this.display();
  }

  private key(n: number, by: string) {
    const [g, root] = this.tape.at(n);
    const { frames, current } = taskStack(g, g.get(root, "state"));
    const depth = current + "/" + frames.length;
    if (by === "call" || !frames.length) return depth;
    const { file, line } = position(g, frames[0]!);
    return depth + "/" + file + "/" + line;
  }

  private step(dir: number, by: string) {
    if (!["move","line","call"].includes(by)) throw Error("Choose line, call or move");
    const limit = dir < 0 ? 0 : this.tape.header.moves;
    if (this.move === limit) throw Error(dir < 0 ? "At the beginning" : "At the end");
    if (by === "move") return this.go(this.move + dir);
    // Choose the nearest different line (or call depth), in the
    // direction of travel. At either end stop even if it didn't change.
    const start = this.key(this.move, by);
    let n = this.move + dir;
    while (n !== limit && this.key(n, by) === start) n += dir;
    return this.go(n);
  }

  private find(target: Target) {
    const { stride } = this.tape.header, cuts = this.tape.cuts;
    for (let n = this.move; n > 0;) {
      const index = Math.floor((n - 1) / stride), base = index * stride;
      // A store or allocation rebuilds the immutable heap map, even
      // for an equal value. Identical roots rule out both for this span.
      const heap = (i: number) => cuts.get(cuts.get(cuts.roots[i]!, "state"), "heap");
      if ("ref" in target && heap(index) === heap(index + 1)) { n = base; continue; }
      const g = this.tape.page(index);
      while (n > base) {
        const i = n - base;
        const hit = written(g, g.roots[i-1]!, g.roots[i]!, target, n-1);
        if (hit) return hit;
        n--;
      }
    }
    throw Error("No earlier write in this run");
  }

  command(input: string) {
    const [verb, arg, extra] = input.trim().split(/\s+/);
    if (!verb || verb === "stack") return this.display();
    if (verb === "help") return help;
    if (verb === "log") {
      const g = this.tape.cuts, root = g.roots.at(-1)!;
      return g.list(g.get(root, "log")).reverse().map(p => {
        const q = g.get(p, 0), a = g.get(p, 1), op = g.tag(q);
        const detail = op === "write" ? " " + g.num(g.get(q,0)) + " " + JSON.stringify(g.bytes(g.get(q,1)).toString())
          : op === "read" ? " " + g.num(g.get(q,0)) + " " + g.num(g.get(q,1)) : "";
        const answer = g.tag(a) === "number" ? g.nat(g.get(a,0)) : JSON.stringify(g.bytes(g.get(a,0)).toString());
        return op + detail + " → " + answer;
      }).join("\n") || "(no host requests)";
    }
    if (extra) throw Error("Unexpected argument " + extra);
    if (verb === "up" || verb === "down") {
      const next = this.level + (verb === "up" ? 1 : -1);
      if (next < 0 || next >= this.state.frames.length) throw Error("No such frame");
      return this.go(this.move, next);
    }
    if (verb === "goto" && arg && /^\d+$/.test(arg)) return this.go(Number(arg));
    if (verb === "back" || verb === "next") return this.step(verb === "back" ? -1 : 1, arg || "line");
    if ((verb === "who" || verb === "print") && arg) {
      const state = this.state;
      const { value, target } = state.lookup(this.level, arg);
      const label = arg + " = " + state.show(value);
      if (verb === "print") return label;
      const { move, level, action } = this.find(target);
      return label + "  " + action + " in move " + (move+1) + "\n" + this.go(move, level);
    }
    throw Error("Type help for commands");
  }
}
