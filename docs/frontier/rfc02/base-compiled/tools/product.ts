// On a successful call the denominator divides the dividend. Thus
// |a * div(b, d)| = |a| * (|b| / d). Products proves the range and
// propagation rules for this change, including an error in the divisor.
import { check, show, type Term } from "./lower";

type Register = (name: string, body: string) => void;

export function product(name: string, mul: Term, register: Register) {
    const [left, quotient] = mul.xs;
    const [right, divisor] = quotient!.xs;
    check(quotient!.op === "div" && divisor?.op === "gcd", "expected division by gcd");
    const a = show(left!), b = show(right!);
    const [u, v] = divisor!.xs.map(show);
    check(a === "x" && b === "y" && u === b && v === a, "unsupported operand order");
    const args = `t.args.${a} t.args.${b} t.ranges.${a} t.ranges.${b} omega omega _`;
    const rule = (lemma: string, branch: string) =>
        `prod.${lemma} ${args}\n    (sym t.in-${branch}.is ∙ t.${divisor!.op}.ensures.value.0)`;
    register(name + "-nonzero_div-result", rule("positive", "Ok"));
    register(name + "-returns-in-Ok", `rw (t.abs_product.ensures.value, t.magnitude.ensures.number, t.magnitude-in-Ok.ensures.number)
  (${rule("product", "Ok")})`);
    register(name + "-returns-in-Err", rule("error", "Err"));
    return `match ${divisor!.op}(${u}, ${v}) {
    Ok(d) => return abs_product(magnitude(${a}), magnitude(${b}) / d),
    Err(t) => return Err(t),
}`;
}

// Both callers discharge a zero argument using a lemma about the other
// argument. A checked absolute value also contributes its postcondition.
export function zero(name: string, arg: string, value: Term, register: Register) {
    const key = "then-" + arg + "-eq0";
    const other = arg === "x" ? "y" : "x";
    let rewrite = "t.if-" + arg + "-eq0.is";
    if (value.op === "checked_abs") {
        const call = arg === "x" ? "checked_abs" : "checked_abs-" + key;
        rewrite = `(t.${call}.ensures.value, ${rewrite})`;
    } else check(value.op === "0", "unknown zero case");
    const lib = value.op === "0" ? "prod" : "ck";
    const range = lib === "ck" ? " t.ranges." + other : "";
    const lemma = arg === "x" ? "first" : "second";
    register(name + "-returns-" + key, `rw ${rewrite} (${lib}.${lemma} t.args.${other}${range})`);
}
