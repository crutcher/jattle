// Translate the pure part of a path in tandem. The left side is AnTT,
// the right side is Rattle. Unknown expressions stop the translation.
import { show, stop, type Term } from "./lower";

export type Job = {
    name: string; rattle: string; file?: string; label: string; id: number;
    args: string[]; tree: Term; result: "word" | "bit" | "checked" | "pair";
    steps: number; guard?: "srem" | "sdiv"; split?: number; join?: number;
};

type Code = [string, string];
function expr(t: Term, hole?: string): Code {
    if (hole && show(t) === hole) return ["r", "r"];
    const [[a, x] = [], [b, y] = [], [c, z] = []] = t.xs.map(s => expr(s, hole));
    switch (t.op) {
        case "x": case "y": case "0": case "2": return [t.op, t.op];
        case "flipsign": case "flipsign_int":
            return [`(cond (negative 64 ${b}) (minus 64 ${a}) ${a})`,
                t.op === "flipsign" ? `flipsign(${x}, ${y})` : `if ${y} >= 1 << 63 { ${x}.wrapping_neg() } else { ${x} }`];
        case "cttz_int": return [`(low_zeros 64 ${a})`, `zeros(${x}) as u64`];
        case "⊻": return [`(bit_xor ${a} ${b})`, `(${x} ^ ${y})`];
        case "-": return [`(sub ${a} ${b})`, `${x}.wrapping_sub(${y})`];
        case "*": return [`(${a} * ${b} % 2 ^ 64)`, `${x}.wrapping_mul(${y})`];
        case "+": return [`(add ${a} ${b})`, `${x}.wrapping_add(${y})`];
        case "tuple": return [`(${a}, ${b})`, `(${x}, ${y})`];
        case "rem": case "checked_srem_int": return [`(srem 64 ${a} ${b})`, `srem(${x}, ${y})`];
        case "div": case "checked_sdiv_int": return [`(sdiv 64 ${a} ${b})`, `sdiv(${x}, ${y})`];
        case "iszero": return [`(cond (eqb ${a} 0) true false)`, `(${x} == 0)`];
        case "!": return [`(not ${a})`, `!${x}`];
        case "!=": return [`(not (cond (eqb ${a} ${b}) true false))`, `(${x} != ${y})`];
        case "signbit": return [`(less ${a} 0)`, `signed_lt(${x}, 0)`];
        case "&": return [`(${a} && ${b})`, `(${x} & ${y})`];
        case "ifelse": return [`(cond ${a} ${b} ${c})`, `if ${x} { ${y} } else { ${z} }`];
        default: return stop("expression " + show(t));
    }
}

export function emit(j: Job) {
    const nested = j.guard && !j.tree.op.startsWith("checked_");
    const hole = nested ? show(j.tree.xs[0]!) : undefined;
    const [formula, rt] = expr(j.tree, hole);
    const body = nested ? `let r = ${j.guard} 64 x y in ${formula}` : formula;
    const test = "y != 0" + (j.guard === "sdiv" ? " && !((x == 1 << 63) & (y == u64::MAX))" : "");
    const code = nested ? `match ${j.guard === "srem" ? "remainder" : "div"}(x, y) {
    Ok(r) => Ok(${rt}),
    Err(t) => Err(t),
}` : j.guard ? `if ${test} { Ok(${rt}) } else { Err(2) }` : rt;
    return {body, code};
}

export function paths(j: Job, body: string) {
    const vars = j.args.join(" ");
    const ts = j.args.map(() => "ℕ → ").join("");
    const prefix = j.guard ? `abbrev pub ok : ${ts}Bool
ok ${vars} = fits_checked ${j.guard}_int 64 x y

` : "";
    const answer = `(answer ${vars})`;
    const ending = j.result === "pair" ? "pair" : j.result === "bit" ? "bool" : "i";
    const ty = j.result === "pair" ? "ℕ × ℕ" : j.result === "bit" ? "Bool" : "ℕ";
    const value = `(returned (${ending} ${answer}))`;
    const output = j.guard ? `(cond (ok x y) ${value} divide)` : value;
    let proof = `ends ${j.steps} _ _ refl`;
    let selection = "";
    if (j.guard) {
        const n = j.split! + 1;
        let success = "(ends " + (j.steps-n) + " _ _ refl)";
        if (j.join !== undefined) {
            const [val, choice] = j.tree.xs;
            const [test, yes, no] = choice!.xs;
            const [left, right] = test!.xs;
            if (choice!.op !== "ifelse" || test!.op !== "&" || right!.op !== "!=")
                stop("unsupported select " + show(choice!));
            const at = (t: Term) => expr(t, show(val!))[0];
            const [a,b] = right!.xs.map(at);
            const p = at(left!), q = `(cond (eqb ${a} ${b}) true false)`;
            const u = at(yes!), v = at(no!);
            selection = `  let r = ${j.guard} 64 x y in
  let s = after_value (moved ${n-1} (entry x y)) (i r) in
  let t = moved ${j.join-1} s in
  let joined = after_value t (i (cond (${p} && not ${q}) ${u} ${v})) in
  let pick : moved ${j.join} s ≡ joined = ap (after_value t) (choose ${p} ${q} ${u} ${v}) in
`;
            success = `(before ${j.join} s joined _ pick (ends ${j.steps-n-j.join} _ _ refl))`;
        }
        proof = `branch ${n} (entry x y) (checked (moved ${n-1} (entry x y)) (${j.guard} 64 x y))
    (ok x y) ${value} divide refl
    ${success} (ends 0 _ _ refl)`;
    }
    if (j.tree.op === "!") proof = `let e = ${expr(j.tree.xs[0]!)[0]} in
  ends ${j.steps} (entry x) _ (negated e)`;
    return `-- ${j.label}. Step counts come from the sample call and are checked here.
from Prim.Native.Nat use ℕ, bit_xor, ◌%◌, ◌*◌, ◌^◌
from native.Bool use eqb
from std.Bool use Bool, cond, false, true, not, ◌&&◌
from std.List use [], ◌∷◌
from std.Path use ap, refl, ◌≡◌
from julia.State use State, returned
from julia.Bits use fits_checked, low_zeros, minus, negative, sdiv, srem
from julia.Names use sdiv_int, srem_int
from julia.Rows use bool
from unknown.BaseCommon use Ends, add, ends, i, less, moved, sub
from unknown.Reads use after_value
from words.Replay use before, branch, checked, choose, divide, pair, start, negated

abbrev pub entry : ${ts}State
entry ${vars} = start ${j.id} [ ${j.args.map(x => "i " + x).join(", ")} ]

${prefix}abbrev pub answer : ${ts}${ty}
answer ${vars} = ${body}

pub program : (${vars} : ℕ) → Ends (entry ${vars}) ${output}
program ${vars} =
${selection}  ${proof}
`;
}
