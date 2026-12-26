
// ---- terms, as `antt nf` prints them
export type T = { op: string; args: T[] };
export const atom = (op: string): T => ({ op, args: [] });
export function parse(s: string): T {
  const ts = s.replaceAll("[]", "nil").match(/[()\[\]|]|[^\s()\[\]|]+/g)!; let p = 0;
  const skip = () => { let d = 0; do { const t = ts[p++]!; if (t === "(") d++; if (t === ")") d--; } while (d > 0); };
  const name = (t: string) => t.replace(/^.*\.(?=[^.]+$)/, "");
  function one(): T {
    const t = ts[p++]!;
    if (t === "(") { const e = expr(); if (ts[p++] !== ")") throw new Error(`parse at ${ts.slice(p - 6, p + 3).join(" ")}`); return e; }
    if (t === "λ") { const xs: string[] = []; for (;;) { const x = ts[p++]!; xs.push(x.replace(/\.$/, "")); if (x.endsWith(".")) break; } return { op: `λ ${xs.join(" ")}`, args: [expr()] }; }
    if (t === "elim") {
      const of = one(); if (ts[p] === "as") { p++; skip(); }
      const cases: T[] = []; p++;  // [
      while (ts[p - 1] !== "]") { let pat = ""; while (ts[p] !== "↦") pat += name(ts[p++]!) + " "; p++; cases.push({ op: pat.trim(), args: [expr()] }); p++; }
      return { op: "elim", args: [of, ...cases] };
    }
    return atom(t === "nil" ? "[]" : /^\d+$/.test(t) ? t : name(t));
  }
  function expr(): T {
    let f = one(); const args: T[] = [];
    while (p < ts.length && ![")", "]", "|", "∷", "↦"].includes(ts[p]!)) args.push(one());
    if (args.length) f = f.args.length ? { op: "apply", args: [f, ...args] } : { op: f.op, args };
    if (ts[p] === "∷") { p++; f = { op: "∷", args: [f, expr()] }; }
    return f;
  }
  return expr();
}
const B64 = 1n << 64n, B63 = 1n << 63n;
export const lit = (t: T) => /^\d+$/.test(t.op) ? BigInt(t.op) : undefined;
export const shape = (t: T): string => t.args.length ? `${t.op}(${t.args.map(shape).join(",")})` : t.op;
// the same term with the names that the other files give to it. Whether it's the same, the checker says in the end
export function nice(t: T): T {
  t = { op: t.op, args: t.args.map(nice) };
  const [a, b] = t.args;
  if (t.op === "apply" && a!.op === "elim" && /^false\(λ (\S+) (\S+)\(\2\)\)\|true\(λ (\S+) (\S+)\(\3\)\)$/.test(a!.args.slice(1).map(shape).join("|"))) return { op: "cond", args: [a!.args[0]!, ...t.args.slice(1)] };
  if (t.op === "elim" && a!.op === "compare") {
    const [x, y] = a!.args as [T, T];
    const by = t.args.slice(1).map(shape).join(" ");
    if (by === "lt(true) eq(true) gt(false)") {
      if (y.op === "lifted") {
        if (x.op === "suc" && x.args[0]!.op === "lifted") return { op: "less", args: [x.args[0]!.args[1]!, y.args[1]!] };
        if (x.op === "lifted") return { op: "at_most", args: [x.args[1]!, y.args[1]!] };
        if (lit(x) !== undefined) return { op: "less", args: [atom(String((lit(x)! - 1n + B63) % B64)), y.args[1]!] };
      }
      return x.op === "suc" ? { op: "ltb", args: [x.args[0]!, y] } : { op: "leb", args: [x, y] };
    }
    if (by === "lt(false) eq(true) gt(false)") return { op: "eqb", args: [x, y] };
  }
  if (t.op === "◌%◌" && lit(b!) === B64 && a!.op === "◌+◌") {
    const [x, y] = a!.args as [T, T];
    if (lit(y) === B63) return { op: "lifted", args: [atom("64"), x] };
    if (lit(y) !== undefined && lit(y)! > B63) return { op: "sub", args: [x, atom(String(B64 - lit(y)!))] };
    if (y.op === "◌-◌" && lit(y.args[0]!) === B64) return { op: "sub", args: [x, y.args[1]!] };
    return { op: "add", args: [x, y] };
  }
  return t;
}
export function show(t: T, inner = false): string {
  const p = (s: string) => inner ? `(${s})` : s;
  if (lit(t) === B64) return p("2 ^ 64");
  if (!t.args.length) return t.op;
  if (/^◌\S+◌$/.test(t.op) && t.args.length === 2) return p(`${show(t.args[0]!, true)} ${t.op.slice(1, -1)} ${show(t.args[1]!, true)}`);
  if (/^(elim|λ|apply|record)/.test(t.op)) fail(`a term that the script can't write: ${shape(t).slice(0, 300)}`);
  return p(`${t.op} ${t.args.map(a => show(a, true)).join(" ")}`);
}

export function fail(why: string): never { throw Error("stops: " + why); }
