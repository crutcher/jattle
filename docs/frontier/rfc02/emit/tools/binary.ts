// Recognise the binary loop with the same symbolic lowerer as base-compiled.
// This rule emits bounded paths. The library in base/specs/Paths checks
// how the caller and temporaries survive each one.
import { check, lower, method, show, stop, term, type Term } from "../../base-compiled/tools/lower";
import { read } from "./image";

const image = read("../unknown-inputs/src/BaseImage.antt");
export const baseWorld = Number([...image.matchAll(/^  adds .+ -- (\d+)$/gm)].at(-1)![1]) + 1;
const outer = method(image, "gcd", "intfuncs", 53);
export const baseEvent = Number(image.split("  adds " + outer.label + ",")[1]!.match(/^ +-- (\d+)/)![1]);
const inner = method(image, "_gcd", "intfuncs", 80);
export const baseMethods = [outer, inner].map((m, i) => ({
  name: i === 0 ? "Base.gcd" : "Base._gcd", arity: m.argc, slots: m.slots.length - 1, code: m.code, vector: false,
}));

// Bind equal subexpressions once. Pass the arithmetic helpers their
// checked shift ranges before using the results in another operation.
function section(terms: Term[]) {
  const lines: string[] = [], bound = new Map<string, string>();
  const calls = new Map<string, string>();
  function expr(t: Term): string {
    if (!t.xs.length) return t.op;
    const key = show(t);
    if (bound.has(key)) return bound.get(key)!;
    const args = t.xs.map(expr);
    const [a, b] = args;
    let text: string;
    switch (t.op) {
      case "abs": text = `magnitude(${a})`; break;
      case "trailing_zeros": text = `zeros(${a})`; break;
      case "-": text = `minus(${a}, ${b})`; break;
      case "distance": text = `magnitude(${expr(term("-", ...t.xs))})`; break;
      case "min": text = `least(${a}, ${b})`; break;
      case ">>":
        lines.push(`if ${a} >= 1 << 63 || ${b} >= 64 { return None; }`);
        text = `right(${a}, ${b})`; break;
      case "<<":
        lines.push(`if ${b} >= 64 { return None; }`);
        text = `left(${a}, ${b})`; break;
      default: return stop(`uncovered word operation ${t.op}`);
    }
    const name = "v" + bound.size;
    lines.push(`let ${name} = ${text};`);
    bound.set(key, name);
    calls.set(name, "t." + text.split("(")[0] + "-" + name);
    return name;
  }
  const values = terms.map(expr);
  // Rewrite a use before its inputs, including common subexpressions.
  const results = values.map(v => v === "k" ? "h.field-2" :
    (calls.get(v) ?? stop("no value binding for " + v)) + ".result").join(" ");
  const rewrite = [...calls.values()].reverse().map(c => c + ".ensures.value").join(",\n         ");
  return { values, results, rewrite, bound, calls, lines: lines.join("\n            ") };
}

export function binary() {
  const inputs = [term("x"), term("y")];
  const common = lower(outer, inputs);
  check(show(common).includes("_gcd(x,y)"), "missing direct call to _gcd");
  const back = inner.code.findIndex((s, i) => /^goto \d+$/.test(s) && Number(s.slice(5)) <= i + 1);
  check(back >= 0, "expected one back edge");
  const head = Number(inner.code[back]!.slice(5));
  const test = inner.code.findIndex(s => s.startsWith("gotoifnot "));
  const branch = /^gotoifnot \(ssa (\d+)\) (\d+)$/.exec(inner.code[test]!) ?? stop("no loop test");
  check(Number(branch[2]) === back + 2, "unexpected loop exit");
  const live = ["k", "a", "b", "za"];
  const guard = lower(inner, inputs, { first: head, end: test + 1, live, outputs: ["%" + branch[1]] });
  check(show(guard) === "out(!=(a,0))", "loop guard");
  const start = section(lower(inner, inputs, { first: 1, end: head, outputs: live }).xs);
  const step = section(lower(inner, inputs, { first: test + 2, end: back + 1, live, outputs: live }).xs);
  const exit = section([lower(inner, inputs, { first: back + 2, end: inner.code.length + 1, live, outputs: [] })]);
  // The split points in BaseInner.ticks15 and BaseOuter are checked
  // independently in the path lemmas. A new cost fails the contract.
  const code = `//! Generated from ${outer.label} and ${inner.label} by emit.ts.
use super::Point;
use word::{magnitude, zeros, right, left, less, minus};
ghost { use Rattle.base_jump.specs.Paths as G };

pub const WORLD: usize = ${baseWorld};

fn least(x: u64, y: u64) -> u64
    ensures { result ≡ G.least x y }
{
    if less(y, x) { y } else { x }
}

pub(crate) fn decode(p: Point) -> Option<(usize, Point)>
    ensures { specs.Plan p result }
{
    match p {
        Point::Start(x, y) => {
            if x == 0 || y == 0 || x == 1 << 63 { return None; }
            ${start.lines}
            return Some((326, Point::Head(x, y, ${start.values.join(", ")}, None)));
        }
        Point::Head(x, y, k, a, b, za, _) => {
            if a == 0 {
                ${exit.lines.replaceAll("\n", "\n    ")}
                return Some((251, Point::Ready(x, y, ${exit.values[0]})));
            }
            ${step.lines}
            return Some((328, Point::Head(x, y, ${step.values.join(", ")}, Some((a, b, za)))));
        }
        Point::Ready(x, y, r) => { return Some((1, Point::Done(x, y, r))); },
        Point::Done(_, _, _) => None,
    }
}
`;
  const count = start.bound.get("trailing_zeros(y)") ?? stop("no shift count for y");
  const proof = `-- Generated bindings for ${inner.label} by emit.ts.
from RattleGenerated.Prelude use ThisTarget
mod Row ⦃this_target : ThisTarget⦄ where

use Rattle.base_jump.crate.needs as needs
use Rattle.base_jump.specs.Paths as G
use Rattle.base_jump.specs.Cursor as C
from native.Bool use eqb-eq-false_iff
from unknown.BaseNumbers use shl
from std.Option use none, some
from std.Path use refl, sym
from std.Logic use inl, inr

pub row-decode-returns-in-Start {𝓁} : needs.row-decode-returns-in-Start-goal {𝓁}
row-decode-returns-in-Start t =
  let x = t.in-Start.field-0 in
  let y = t.in-Start.field-1 in
  let g = G.head x y ${start.results} none in
  C.represent t.args.p g 326 (G.start x y) (G.prepare x y) t.in-Start.is
    (rw (${start.rewrite}) refl)
    (G.init x y ((eqb-eq-false_iff x 0).1 t.if-x-eq0.is, (eqb-eq-false_iff y 0).1 t.if-y-eq0.is,
      (eqb-eq-false_iff x 9223372036854775808).1 t.if-x.is)
      (rw (sym ${start.calls.get(count)}.ensures.value) t.if-${count}-ge64.is), inr refl, refl)

pub row-decode-returns-then-a-eq0 {𝓁} : needs.row-decode-returns-then-a-eq0-goal {𝓁}
row-decode-returns-then-a-eq0 t =
  let h = t.in-Head in
  let f = G.head h.field-0 h.field-1 h.field-2 0 h.field-4 h.field-5 h.field-6 in
  let g = G.ready h.field-0 h.field-1 in
  C.represent t.args.p (g ${exit.results}) 251 f (g (shl 64 h.field-4 h.field-2))
    (rw (t.in-Head.is, t.if-a-eq0.is) refl) (rw (${exit.rewrite}) refl)
    (G.exit h.field-0 h.field-1 h.field-2 h.field-4 h.field-5 h.field-6 t.if-k-ge64.is, inr refl, refl)

pub row-decode-returns-in-Head {𝓁} : needs.row-decode-returns-in-Head-goal {𝓁}
row-decode-returns-in-Head t =
  let h = t.in-Head in
  let f = G.head h.field-0 h.field-1 h.field-2 h.field-3 h.field-4 h.field-5 h.field-6 in
  let g = G.head h.field-0 h.field-1 ${step.results} (some (h.field-3, h.field-4, h.field-5)) in
  C.represent t.args.p g 328 f (G.advance h.field-0 h.field-1 h.field-2 h.field-3 h.field-4 h.field-5)
    t.in-Head.is (rw (${step.rewrite}) refl)
    (G.step h.field-0 h.field-1 h.field-2 h.field-3 h.field-4 h.field-5 h.field-6
      ((eqb-eq-false_iff h.field-3 0).1 t.if-a-eq0.is) t.if-za-ge64.is, inr refl, refl)

pub row-decode-returns-in-Ready {𝓁} : needs.row-decode-returns-in-Ready-goal {𝓁}
row-decode-returns-in-Ready t =
  let h = t.in-Ready in
  let g = G.done h.field-0 h.field-1 h.field-2 in
  C.represent t.args.p g 1 (G.ready h.field-0 h.field-1 h.field-2) g t.in-Ready.is refl
    ((λ p. refl), inl refl, refl)
`;
  return { code, proof };
}
