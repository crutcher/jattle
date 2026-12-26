// A second storage class. A bounds-checked load depends on the heap.
// Infer all instruction positions and writes as for a scalar path. The
// extra equalities justify the reads inside length and getindex.
import { world, type Body } from "./image";
import { paths } from "./paths";
import { expose, listOf, rt, spec, stores } from "./write";

export function compileVector(m: Body) {
  const rounds = paths(m);
  const p = rounds[0]!;
  if (rounds.length !== 1 || p.back || p.end !== p.start || p.sizeAt === undefined ||
      p.indexAt === undefined || !p.index || p.guards.length !== 1 ||
      p.guards[0]!.spec !== `at_most ${p.index} size` || !p.guards[0]!.value)
    throw Error("need one read per round, guarded by i <= length(v)");
  const method = "fun_" + m.name;
  const l = m.slots, n = m.code.length, j = p.index, k = p.moves, pc = p.start;
  const inputs = [...p.inputs.values()];
  const ints = inputs.flatMap(c => c.value.kind === "int" ? [c.value.rt] : []);
  if (!ints.includes(j)) throw Error("expected an integer slot as the index");
  const names = [...ints, "size", "val"];
  const ns = names.join(" ");
  const typed = names.map(x => ", " + x + ": u64").join("");
  const sl = expose(l, "sl", p, 0), vs = expose(n, "vs", p, 1);
  const pre = [`length sl ≡ ${l}`, `length vs ≡ ${n}`,
    ...inputs.map(c => `get_elem? ${c.place} ${c.index} ≡ some (some (${spec(c.value)}))`)];
  const b = pre.length;
  pre.push("size ≡ length xs", `less size ${j} ≡ false`, `sub ${j} 1 < length xs`,
    `get_elem? xs (sub ${j} 1) ≡ some val`);
  const out = `frame ${method} ${pc} (slots sl ${ns}) (vals vs ${ns})`;
  const before = `frame ${method} ${pc} ${listOf(l, "sl", p)} ${listOf(n, "vs", p)}`;
  const states = [`let s0 = here (${before}) fs h in`];
  const terms: string[] = [];
  function at(offset: number, step: string, proof: string) {
    const z = terms.length;
    states.push(`let t${z} = moved ${offset - last} s${z} in`);
    if (offset < p.indexAt! + 40) states.push(`let s${z + 1} = ${step.replaceAll("@", "t" + z)} in`);
    terms.push(`ap (moved ${k - offset - 1}) (${proof.replaceAll("@", "t" + z)})`);
    last = offset + 1;
  }
  function load(offset: number, cell: string, reason: string) {
    const v = `(some (some (${cell})))`;
    at(offset, `after_read @ ${v}`, `reading @ (todo @) ${v} (${reason} vector xs h live)`);
  }
  let last = 0;
  load(p.sizeAt, "tuple (len xs)", "size_is");
  at(p.guards[0]!.at, "after_test @ true", "ap (after_test @) le");
  load(p.indexAt + 25, "tuple (len xs)", "size_is");
  at(p.indexAt + 29, "after_test @ true", "ap (after_test @) ok");
  load(p.indexAt + 38, "element_at vector.mem.p 0", "mem_is");
  at(p.indexAt + 39, `after_value @ (element_at vector.mem.p (sub ${j} 1))`, `point vector xs @ live ${j} ok`);
  at(p.indexAt + 40, "", `fetch vector xs @ live (sub ${j} 1) ok`);

  const specText = `-- Generated from ${m.decl} by emit.ts.
from Prim.Native.Nat use ℕ, ◌<◌
from native.List use set, length, get_elem?
from native.Bool use ltb
from std.Bool use true, false
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use ap, sym, refl, ◌≡◌, ◌∙◌
from julia.State use Cell
from julia.Lists use len
from julia.Rows use int, bool
from basis.Frames use frame, fn
from unknown.Common use moved, less, at_most, add, sub
from unknown.Local use cells, uncells
from unknown.Reads use after_test, after_read, after_value, reading, todo
from unknown.Arrays use size_is, mem_is, tuple, point, fetch, get_word
from unknown.Memories use element_at
from Rattle.reader.specs use obj, vector, ${method}, len_eq, word_eq
from Rattle.jump.specs.Rule use here, expand
from Rattle.vector_jump.specs.Read use ReadPath

abbrev pub Pre : List Cell → List Cell → List ℕ → ${"ℕ → ".repeat(names.length)}Type 0
Pre sl vs xs ${ns} =
  ${pre.map(f => "(" + f + ")").join(" ×\n  ")}

abbrev pub slots : List Cell → ${"ℕ → ".repeat(names.length)}List Cell
slots sl ${ns} = ${stores("sl", p)}

abbrev pub vals : List Cell → ${"ℕ → ".repeat(names.length)}List Cell
vals vs ${ns} = ${stores("vs", p)}

pub valid : (sl vs : List Cell) (xs : List ℕ) (${ns} : ℕ) → Pre sl vs xs ${ns} →
    ReadPath xs (frame ${method} ${pc} sl vs) ${k} (${out})
valid sl vs xs ${ns} pre fs h live =
  ${[...sl.eqs, ...vs.eqs].join("\n  ")}
  let eq = len_eq xs in
  let sizeEq : size ≡ len xs = pre.${b} ∙ eq in
  let bd : sub ${j} 1 < len xs = rw (← eq) pre.${b + 2} in
  let valueEq = sym (word_eq xs (sub ${j} 1) val pre.${b + 3} bd) in
  let ok : ltb (sub ${j} 1) (len xs) ≡ true = grind in
  let le : at_most ${j} (len xs) ≡ true = grind in
  ${states.join("\n  ")}
  rw (${sl.name}, ${vs.name}, sizeEq, valueEq)
    (${terms.join(" ∙\n     ")})
`;
  const storesRt = [...p.writes.values()].map(c =>
    `    ${c.place}[${c.index}] = Some(${rt(c.value, true)});`).join("\n");
  const guards = inputs.map(c =>
    `    let Some(${rt(c.value, true)}) = ${c.place}[${c.index}] else { return 0; };`).join("\n");
  const slices = "sl: &mut [Option<Word>], vs: &mut [Option<Word>], xs: &[u64]";
  const post = `(frame ${method} ${pc} sl.old vs.old) ${k} (frame ${method} ${pc} sl.new vs.new)`;
  const code = `//! Generated from ${m.decl} by emit.ts.
use reader::Word;
use transcribe::bits::slt64;
ghost { use Rattle.vector_jump.specs.Row as G };
ghost { from basis.Frames use frame };
ghost { from Rattle.reader.specs use ${method} };

pub const WORLD: usize = ${world};

fn store(${slices}${typed})
    requires { G.Pre sl.old vs.old xs.now ${ns} }
    ensures { (sl.new ≡ G.slots sl.old ${ns}) × (vs.new ≡ G.vals vs.old ${ns}) }
{
${storesRt}
}

fn path(${slices}${typed})
    requires { G.Pre sl.old vs.old xs.now ${ns} }
    ensures { specs.ReadPath xs.now ${post} }
{
    store(sl, vs, xs, ${names.join(", ")});
}

pub fn enter(pc: usize, ${slices}, left: usize) -> usize
    ensures {
        (result ≤ left) × specs.ReadPath xs.now (frame ${method} pc sl.old vs.old)
          result (frame ${method} pc sl.new vs.new)
    }
{
    if pc != ${pc} || sl.len() != ${l} || vs.len() != ${n} || left < ${k} { return 0; }
${guards}
    let size = xs.len() as u64;
    if slt64(size, ${j}) { return 0; }
    let offset = ${j}.wrapping_sub(1) as usize;
    if offset >= xs.len() { return 0; }
    path(sl, vs, xs, ${ints.join(", ")}, size, xs[offset]);
    ${k}
}
`;
  const proof = `-- Generated from ${m.decl} by emit.ts.
from RattleGenerated.Prelude use ThisTarget
mod Row ⦃this_target : ThisTarget⦄ where

use Rattle.vector_jump.crate.needs as needs
use Rattle.vector_jump.specs.Row as G

pub row-path-returns {𝓁} : needs.row-path-returns-goal {𝓁}
row-path-returns t =
  rw (t.end-sl, t.end-vs, t.store.ensures.value.0, t.store.ensures.value.1)
    (G.valid t.args.sl.old t.args.vs.old t.args.xs.now ${names.map(x => "t.args." + x).join(" ")} t.requires)
`;
  return { code, specText, proof };
}
