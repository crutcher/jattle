// A specialisation for a binary gcd loop. Check the live slots and
// the expression on each edge before selecting the arithmetic lemmas.
// The theorem about the source is BaseLoop.inner, independently of
// this pattern matcher. A changed image needs that theorem again.
import { check, lower, method, show, stop, term } from "./lower";

export function binary(image: string) {
    const m = method(image, "_gcd", "intfuncs", 80);
    const back = m.code.findIndex((s, i) => /^goto \d+$/.test(s) && Number(s.slice(5)) <= i + 1);
    check(back !== -1, "expected a binary loop");
    const head = Number(m.code[back]!.slice(5));
    const exit = m.code.findIndex(s => s.startsWith("gotoifnot "));
    const branch = /^gotoifnot \(ssa (\d+)\) (\d+)$/.exec(m.code[exit]!) ?? stop("missing loop test");
    const end = Number(branch[2]);
    check(Number(branch[1]) === exit && end === back + 2, "unexpected loop control flow");
    const args = [term("x"), term("y")];
    const live = ["a", "b", "za", "k"];
    const init = lower(m, args, {first: 1, end: head, outputs: live});
    const next = lower(m, args, {first: exit + 2, end: back + 1, live, outputs: live});
    const value = lower(m, args, {first: end, end: m.code.length + 1, live, outputs: []});
    const guard = lower(m, args, {first: head, end: exit + 1, live, outputs: ["%" + branch[1]]});
    console.log(m.label, show(init), show(guard), show(next), show(value));
    check(show(init) === "out(abs(x),abs(>>(y,trailing_zeros(y))),trailing_zeros(x),min(trailing_zeros(x),trailing_zeros(y)))", "loop entry");
    check(show(guard) === "out(!=(a,0))", "loop condition");
    check(show(next) === "out(distance(>>(a,za),b),min(>>(a,za),b),trailing_zeros(-(>>(a,za),b)),k)", "loop step");
    check(show(value) === "<<(b,k)", "loop exit");

    // The shifted right input is divisible by the power of two.
    // Taking the magnitude first allows both right shifts to be unsigned.
    return `/// Base._gcd on the inputs passed by gcd.
pub fn inner(x: u64, y: u64) -> u64
    requires { bin.eligible x y }
    ensures number { result ≡ divisor x y }
    ensures machine { Callee ${m.id} [ i x, i y ] (i result) }
{
    let mut a = magnitude(x);
    let mut b = magnitude(y);
    let mut z = zeros(a);
    let t = zeros(b);
    let k = common(z, t);
    b = b >> t;
    'reduce: while a != 0 {
        let q = a >> z;
        a = distance(q, b);
        b = least(q, b);
        z = zeros(a);
    }
    b << k
}`;
}
