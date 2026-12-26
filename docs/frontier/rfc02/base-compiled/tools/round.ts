// The RoundDown and RoundUp specialisations in div.jl have a common
// shape. Check the original pair, adjust x, divide and add a correction.
// Keep the second division check. The proof does not assume it redundant.
import { check, show, stop, type Term } from "./lower";
import type { Job } from "./paths";

type Dual = [string, string];
function calc(t: Term, bindings: Map<string, Dual>): Dual {
    const bound = bindings.get(show(t));
    if (bound) return bound;
    const [[a, x] = [], [b, y] = [], [c, z] = []] = t.xs.map(s => calc(s, bindings));
    switch (t.op) {
        case "0": case "x": case "y": case "63": return [t.op, t.op];
        case ">>":
            check(b === "63", "expected sign extension");
            return [`(ashr 64 ${a} 63)`, `mask(${x})`];
        case "|": return [`(bit_or ${a} ${b})`, `(${x} | ${y})`];
        case "⊻": return [`(bit_xor ${a} ${b})`, `(${x} ^ ${y})`];
        case "+%": return [`(add ${a} ${b})`, `${x}.wrapping_add(${y})`];
        case "-": case "-%":
            return t.xs.length === 1
                ? [`(minus 64 (byte ${a}))`, `(if ${x} { 1u64 } else { 0 }).wrapping_neg()`]
                : [`(sub ${a} ${b})`, `${x}.wrapping_sub(${y})`];
        case "<": return [`(less ${a} ${b})`, `signed_lt(${x}, ${y})`];
        case ">": return [`(byte (less ${b} ${a}))`, `if signed_lt(${y}, ${x}) { 1 } else { 0 }`];
        case "!=": return [`(byte (not (eqb ${a} ${b})))`, `if ${x} != ${y} { 1 } else { 0 }`];
        case "ifelse": return [`(cond ${a} ${b} ${c})`, `if ${x} { ${y} } else { ${z} }`];
        default: return stop("rounding operation " + show(t));
    }
}

export function rounded(j: Job) {
    const [guard, error, sum] = j.tree.xs;
    check(show(guard!) === "|(iszero(y),&(==(x,MIN),==(y,18446744073709551615)))"
        && show(error!) === "throw(DivideError)" && sum!.op === "+%", "unsupported branch guard " + show(guard!));
    const [div, correction] = sum!.xs;
    const [num, denom] = div!.xs;
    check(div!.op === "_sdiv_nocheck" && denom!.op === "y", "expected adjusted division");
    const up = num!.xs[1]!.op === "ifelse";
    const map = new Map<string, Dual>();
    const defs: string[] = [], code: string[] = [];
    // Name repeated expressions once in both languages.
    function bind(name: string, t: Term) {
        const [lhs, rhs] = calc(t, map);
        defs.push(`abbrev pub ${name} : ℕ → ℕ → ℕ\n${name} x y = ${lhs}`);
        code.push(`let ${name} = ${rhs};`);
        map.set(show(t), [`(${name} x y)`, name]);
    }
    if (up) bind("offset", num!.xs[1]!);
    else {
        bind("dsign", num!.xs[1]!.xs[0]!);
        bind("nsign", num!.xs[1]!.xs[1]!);
    }
    bind("numerator", num!);
    const [after, addend] = calc(correction!, map);
    const rt = `if (y == 0) | ((x == 1 << 63) & (y == u64::MAX)) {
    Err(2)
} else {
    ${code.join("\n    ")}
    match div(numerator, y) {
        Ok(q) => Ok(q.wrapping_add(${addend})),
        Err(t) => Err(t),
    }
}`;
    // The conditional in the Up adjustment produces a Val. Join it
    // before continuing so that the next primitive sees an integer.
    const prefix = up ? `  let t = moved 72 s in
  let resume = after_value t (i (offset x y)) in
  let pick : moved 73 s ≡ resume = ap (after_value t)
        (select (less y 0) (minus 64 (byte (less x 0))) (byte (less 0 x))) in
  before 73 s resume _ pick (` : "";
    const tail = up ? 90 : 12;
    const step = j.steps - 47 - (up ? 73 : 0) - tail;
    const ending = up ? `(ap (λ n. some (returned (i (add q n)))) (complement (eqb (offset x y) 0)))` : "refl";
    const result = "(cond (test (numerator x y) y) (returned (i (answer x y))) divide)";
    const start = up ? "resume" : "s";
    const path = `branch ${step} ${start} (checked (moved ${step-1} ${start}) q)
    (test (numerator x y) y) (returned (i (answer x y))) divide refl
    (ends ${tail} _ _ ${ending}) (ends 0 _ _ refl)`;
    const body = up ? prefix + path + ")" : "  " + path;
    const module = `-- ${j.label}. Check both guards in the image.
from Prim.Native.Nat use ℕ, bit_or, bit_xor
from native.Bool use eqb
from std.Bool use Bool, cond, not, ◌&&◌
from std.List use [], ◌∷◌
from std.Option use some
from std.Path use ap, refl, ◌≡◌
from julia.State use State, returned
from julia.Bits use minus, sdiv
from unknown.BaseCommon use Ends, add, ends, i, less, moved, sub
from unknown.BaseNumbers use ashr, below_zero
from unknown.Reads use after_value
from words.Replay use before, branch, checked, divide, start
from words.Rounding use byte, complement, enter, pass, select, test

abbrev pub entry : ℕ → ℕ → State
entry x y = start ${j.id} [ i x, i y ]

${defs.join("\n\n")}

abbrev pub ok : ℕ → ℕ → Bool
ok x y = test x y && test (numerator x y) y

abbrev pub answer : ℕ → ℕ → ℕ
answer x y = add (sdiv 64 (numerator x y) y) ${after}

valid : (x y : ℕ) → Ends (pass (entry x y)) ${result}
${up ? "" : "unfolding ashr below_zero\n"}valid x y =
  let s = pass (entry x y) in
  let q = sdiv 64 (numerator x y) y in
${body}

pub program : (x y : ℕ) → Ends (entry x y) (cond (ok x y) (returned (i (answer x y))) divide)
program x y =
  enter x y (entry x y) (test (numerator x y) y) (answer x y) refl refl (valid x y)
`;
    return {code: rt, module};
}
