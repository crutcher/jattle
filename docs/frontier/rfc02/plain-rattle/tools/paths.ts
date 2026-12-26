// At a jump reuse flatten's path theorem. At a return, replay the last
// test at the top level, where there is no caller frame to discard the value.
import { atom, check, group, part, show, terms, text, type Head, type Plain, type Term } from "./plain";

export const call = (p: Plain) => `(start ${p.id} [ ${p.args.map(a => "i " + a).join(", ")} ])`;
export const plain = (p: Plain) => `(λ k. F.plain k ${p.args.join(" ")})`;

// A cell can outlive its number. Pass those cells to the machine lemma only.
function at(p: Plain, lemma: string, dest: string, args: Term[]) {
    const line = part(p.source, new RegExp(`pub ${lemma} : .*≡ at${dest} (.*) \\(vals_of `));
    const extra = terms(line).slice(1 + args.length);
    check(extra.length === p.heads.find(h => h.pc === dest)?.loose.length, lemma);
    return text([...args, ...extra]);
}

function follow(p: Plain, h: Head, t: Term[], path = "s"): string {
    const {pc, slots} = h;
    const indent = "\n" + "  ".repeat(path.length + 2);
    if (t[0] === "cond") {
        const branch = (choice: string, arm: Term) =>
            `${indent}(λ e${path.length}. ${follow(p, h, group(arm), path + choice)})`;
        return `test (suc k) state ${show(t[1]!)} _ _` + branch("t", t[2]!) + branch("f", t[3]!);
    }
    const lemma = `l${pc}_path_${path}`;
    const cost = Number(part(p.source, new RegExp(`pub ${lemma} : .*→ moved (\\d+) `)));
    if (t[0] === "some") {
        check(path.length === 2, "return behind multiple tests");
        const before = Number(part(p.source, new RegExp(`l${pc}_${path} = after_test \\(moved (\\d+) `)));
        return `done state ${show(t[1]!)} (suc k) ${cost}` + indent +
            `  (ap (λ z. (moved ${cost - before - 1} (after_test (moved ${before} state) z)).over) e1)`;
    }
    const dest = part(atom(t[0]!), /^from(\d+)$/);
    const args = at(p, lemma, dest, t.slice(2));
    const facts = [...path.slice(1)].map((_, j) => "e" + (j + 1)).join(" ");
    return `visit state (F.at${dest} w ${args}) _ k ${cost - 1}` + indent +
        `  (F.${lemma} w ${[...slots, ...h.loose].join(" ")} c ${facts}) (loop${dest} k ${args})`;
}

function proof(p: Plain, h: Head) {
    const slots = h.slots.join(" "), loop = "loop" + h.pc;
    const vars = [...h.slots, ...h.loose].join(" ");
    const extra = h.loose.length ? `(${h.loose.join(" ")} : Cell) ` : "";
    return `  ${loop} : (k ${slots} : ℕ) ${extra}(c : Cells ${p.cells}) → Tracks k (F.from${h.pc} k ${slots}) (F.at${h.pc} w ${vars} c)
  ${loop} zero ${vars} c = dry (F.at${h.pc} w ${vars} c) refl
  ${loop} (suc k) ${vars} c =
    let state = F.at${h.pc} w ${vars} c in
    ${follow(p, h, h.tree)}`;
}

export function paths(p: Plain): string {
    const {args, source, heads, entry, cells} = p;
    const h = heads[0]!, loop = "loop" + h.pc;
    const n = part(source, /pub e_path_s : moved (\d+) /);
    const initial = at(p, "e_path_s", h.pc, entry);
    const proofs = heads.map(x => proof(p, x)).join("\n\n");
    return `from Prim.Native.Nat use bit_and, suc, zero, ℕ, ◌%◌, ◌*◌, ◌+◌, ◌-◌, ◌/◌, ◌^◌
from native.Bool use eqb, leb
from std.Bool use cond, false, true
from std.List use [], ◌∷◌
from std.Logic use ◌↔◌
from julia.State use Val, returned
from unknown.Common use Ends
from Rattle.plain_rattle.specs.Fuel use By, Output
from Rattle.plain_rattle.specs.Return use Matches, iff, matches
from std.Path use ap, refl
from julia.State use State, Cell
from std.Option use some, none
from unknown.Common use add, i, less, moved, start, sub
from unknown.Local use Cells, Rest, rest_of, vals_of
from unknown.Reads use after_test
use unknown.${p.module} as F
from Rattle.plain_rattle.specs.Return use Tracks, done, dry, test, through, visit

mod _ (${args.join(" ")} : ℕ) where
  abbrev call : State
  call = ${call(p)}
  abbrev w : Rest
  w = rest_of (moved 1 call)

${heads.length === 1 ? proofs : "  mutual\n" + proofs.replace(/^./gm, "  $&")}

  pub tracks : (k : ℕ) → Tracks k (F.plain k ${args.join(" ")}) call
  tracks k =
    let c = vals_of ${cells} (moved ${n} call) in
    through call (F.at${h.pc} w ${initial} c) (F.plain k ${args.join(" ")}) k k ${n} ${n} (omega) refl
      (${loop} k ${initial} c)
`;
}
