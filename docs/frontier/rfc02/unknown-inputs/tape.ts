// A concrete run suggests distances and sites. AnTT checks every hop
// again with arbitrary inputs, including sites skipped on the example.
import { normal } from "./checker";
import { id, imageName } from "./input";
import { fail } from "./terms";

type Step = { at: number; fn: number; pc: number; tag: number; value: number };
type Site = string | [string, number] | number;

export function trace(expr: string, fuel: number, final = 2): Step[] {
  const raw = normal(`from Prim.Native.Nat use ℕ
from std.List use List, [], ◌∷◌
from unknown.Common use i, start_in
from unknown.${imageName} use image
from unknown.Trace use trace, example, second
abbrev question : List (ℕ × ℕ × ℕ × ℕ)
question = trace ${fuel} (${expr})
`, true);
  const steps = [...raw.matchAll(/\((\d+), (\d+), (\d+), (\d+)\)/g)].map((match, at) => ({
    at, fn: +match[1]!, pc: +match[2]!, tag: +match[3]!, value: +match[4]!,
  }));
  if (!steps.length || steps.length === fuel || steps.at(-1)!.tag !== final) fail("no completed trace for " + expr);
  return steps;
}

export function find(steps: Step[], start: number, site: Site): number {
  const tags: Record<string, number> = { load: 6, store: 7, look: 8, make: 9, test: 12, word: 16 };
  const match = typeof site === "number" ? (s: Step) => s.at === site :
    Array.isArray(site) ? (s: Step) => s.pc === site[1] && s.fn === id(site[0]) :
    site.startsWith("call ") ? (s: Step) => s.tag === 1 && s.value === id(site.slice(5)) :
    site.startsWith("ret ") ? (s: Step) => s.tag === 2 && s.fn === id(site.slice(4)) :
    (s: Step) => s.tag === tags[site];
  return steps.slice(start).find(match)?.at ?? fail("no " + site + " at or after " + start);
}

export class Path {
  private lines: string[] = [];
  private count = 0;
  private close = "";
  constructor(readonly steps: Step[], private next: number, start: string, post: string) {
    this.lines.push("let post : State → Type 0 = " + post + " in", "let s0 = " + start + " in");
  }
  get state() { return "s" + this.count; }
  let(line: string) { this.lines.push("let " + line + " in"); return this; }
  at(site: Site) { return find(this.steps, this.next, site); }
  move(site: Site, after: string, proof: string) {
    const k = this.at(site), n = k - this.next;
    const q = "q" + this.count, s = this.state;
    this.let(q + " = moved " + n + " " + s);
    this.count++;
    this.let(this.state + " = " + after.replaceAll("@", q));
    this.lines.push(`hop ${n+1} ${s} ${this.state} post (${proof.replaceAll("@", q)}) (`);
    this.close += ")";
    this.next = k + 1;
    return this;
  }
  read(cell: string, why: string) {
    const x = "(some (some (" + cell + ")))";
    return this.move("load", "after_read @ " + x, "reading @ (todo @) " + x + " (" + why + ")");
  }
  test(value: boolean, why: string, site: Site = "test") {
    return this.move(site, "after_test @ " + value, "ap (after_test @) (" + why + ")");
  }
  word(site: Site, x: string, why: string) {
    return this.move(site, "after_value @ (i (" + x + "))", "ap (λ j. after_value @ (i j)) (" + why + ")");
  }
  // Insert a separately proved run. It may take a different number of
  // moves on every input. The next distance starts at its return.
  call(site: string, pre: string, tail: string) {
    const begin = this.at("call " + site);
    this.skip(begin, pre);
    return this.resume(find(this.steps, begin, "ret " + site) + 1, tail);
  }
  skip(to: number, body = "") {
    const n = to - this.next, s = this.state;
    if (n < 0) fail("out of order cut");
    if (n) {
      this.count++;
      this.let(this.state + " = moved " + n + " " + s);
      this.lines.push(`hop ${n} ${s} ${this.state} post refl (`);
      this.close += ")";
      this.next = to;
    }
    if (body) this.lines.push(body.replaceAll("@", this.state));
    return this;
  }
  resume(to: number, tail: string) {
    const s = this.state;
    this.count++;
    this.lines.push(tail.replaceAll("@", s).replaceAll("#", this.state));
    this.close += ")";
    this.next = to;
    return this;
  }
  finish(to: number, proof = "refl") { return this.end(`(${to - this.next}, ${proof})`); }
  end(body: string) {
    return [...this.lines, body.replaceAll("@", this.state) + this.close].join("\n").replace(/^/gm, "  ");
  }
}
