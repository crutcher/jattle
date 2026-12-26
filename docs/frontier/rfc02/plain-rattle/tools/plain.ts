// Read the restricted, fully parenthesised expressions written by flatten.ts.
// Keep both views. AnTT sees the exact input. Rattle uses just the word operations.
export type Term = string | Term[];
export function check(x: unknown, why: string): asserts x {
    if (!x) throw new Error(why);
}
export function terms(line: string): Term[] {
    const stack: Term[][] = [[]];
    for (const word of line.match(/[^ ()]+|[()]/g) ?? []) {
        if (word === "(") stack.push([]);
        else if (word === ")") {
            check(stack.length > 1, line);
            const group = stack.pop()!;
            stack.at(-1)!.push(group);
        } else stack.at(-1)!.push(word);
    }
    check(stack.length === 1, line);
    return stack[0]!;
}
export const show = (t: Term): string => typeof t === "string" ? t : "(" + t.map(show).join(" ") + ")";
export const text = (ts: Term[]) => ts.map(show).join(" ");
export function atom(x: Term): string {
    check(typeof x === "string" && /^[a-z][a-z0-9_]*$|^[0-9]+$/.test(x), "expected atom " + show(x));
    return x;
}
export function group(x: Term): Term[] {
    check(Array.isArray(x), "expected group " + show(x));
    return x;
}
export function part(s: string, r: RegExp): string {
    const m = r.exec(s);
    check(m?.[1], "unsupported flatten output at " + r);
    return m[1];
}
export function expr(t: Term): string {
    if (typeof t === "string") return atom(t);
    const [a, b, c, d] = t;
    if (t.length === 3) {
        if (a === "add" || a === "sub") return expr(b!) + ".wrapping_" + a + "(" + expr(c!) + ")";
        if (a === "less") return "signed_lt(" + expr(b!) + ", " + expr(c!) + ")";
        if (a === "eqb" || a === "bit_and") return "(" + expr(b!) + (a === "eqb" ? " == " : " & ") + expr(c!) + ")";
        if (b === "%" && show(c!) === "(2 ^ 64)") {
            const product = group(a!);
            check(product.length === 3 && product[1] === "*", show(t));
            return expr(product[0]!) + ".wrapping_mul(" + expr(product[2]!) + ")";
        }
    }
    if (t.length === 4 && a === "cond") {
        if (c === "true" && d === "false") return expr(b!);
        // Only lower this exact signed shift. The emitted proof must discharge
        // the sign test from the loop guard, or the build refuses the translation.
        const e = show(d!).match(/^\(([a-z]\w*) \/ 2\)$/)?.[1];
        if (e && show(b!) === "(leb 9223372036854775808 " + e + ")" &&
            show(c!) === "((2 ^ 64) - (((((2 ^ 64) - " + e + ") + 2) - 1) / 2))") return e + " / 2";
    }
    throw new Error("unsupported word expression " + show(t));
}

export interface Head { pc: string; slots: string[]; loose: string[]; tree: Term[] }
export function read(module: string, source: string) {
    const name = part(source, /lowered code of .([a-z]\w*). and the definition/);
    const id = part(source, /inside w g .+ = rest_of .*\(fn (\d+)\)/);
    const cells = part(source, /\(c : Cells (\d+)\)/);
    const args = part(source, /^plain f (.+) =/m).split(" ").map(atom);
    const entry = terms(part(source, /^plain f .+ = (.+)$/m));
    const heads: Head[] = [];
    for (const m of source.matchAll(/^ *(from(\d+)) \(suc f\) (.+?) = (.+)$/gm)) {
        const slots = m[3]!.split(" ").map(atom);
        check(source.includes(m[1] + " zero " + m[3] + " = none"), "unsupported zero-fuel clause");
        const tree = terms(m[4]!);
        check(tree[0] === "cond" && tree.length === 4, "expected a loop test");
        const signature = part(source, new RegExp(`pub at${m[2]} : (.+)`));
        const cells = signature.match(/\(([\w ]+) : Cell\)/);
        const loose = cells ? cells[1]!.split(" ").map(atom) : [];
        heads.push({ pc: m[2]!, slots, loose, tree });
    }
    check(heads.length && entry[0] === "from" + heads[0]!.pc && entry[1] === "f", "expected a direct loop entry");
    check(entry.length === heads[0]!.slots.length + 2, "wrong slot count");
    return { module, name, id, args, entry: entry.slice(2), heads, source, cells };
}
export type Plain = ReturnType<typeof read>;
