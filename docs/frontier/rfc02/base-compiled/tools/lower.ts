// Read the straight sections of code in an export. Each assignment
// changes only this path's slots. SSA references keep the old expression.
export type Term = { op: string; xs: Term[] };
export const term = (op: string, ...xs: Term[]): Term => ({op, xs});
export const show = (t: Term): string => t.xs.length ? t.op + "(" + t.xs.map(show).join(",") + ")" : t.op;
export const stop = (message: string): never => { throw new Error(message); };
export const check = (ok: unknown, message: string) => { if (!ok) stop(message); };

export function method(image: string, name: string, file: string, line: number) {
    const label = name + "‹" + file + "·jl:" + line + "›";
    const start = image.indexOf("\n" + label + " = record {");
    check(start >= 0, "missing " + label);
    const body = image.slice(start).split("\n\n")[0]!;
    const id = image.split("\ntypeof⟨" + name + "⟩ = named ")[1]?.match(/^\d+/)?.[0];
    const argc = Number(body.match(/nargs = (\d+)/)?.[1]) - 1;
    const rows = body.split("code = [")[1]?.split("lines = [")[0] ?? "";
    const code = [...rows.matchAll(/^      (.*?),?  -- (\d+)$/gm)].map((m, i) => {
        check(i + 1 === +m[2]!, "statement numbering at " + label);
        return m[1]!;
    });
    check(id && argc > 0 && code.length, "no body for " + label);
    const slots = ["", ...[...body.split("slots = [")[1]!.split("]")[0]!.matchAll(/'([^']*)'/g)].map(x => x[1]!)];
    return {id: Number(id), label, code, argc, slots};
}

function simplify(op: string, xs: Term[]): Term {
    const [a, b] = xs;
    if (op === "getproperty" && a?.op === "Base") return b!;
    if (op === "isa" && b?.op === "Signed" || op === "isinteger") return term("true");
    if (op === "===" && a?.op.startsWith("Round")) return term(String(a.op === b?.op));
    if (op === "sizeof" && a?.op === "Int") return term("8");
    if (op === "*" && a?.op === "8" && b?.op === "8") return term("64");
    if (op === "-" && a?.op === "64" && b?.op === "1") return term("63");
    if (op === "getfield" && a?.op === "indexed_iterate" && b?.op === "1" && a.xs[0]?.op === "absdiff") {
        const field = a.xs[1]!.op;
        check(field === "1" || field === "2", "absdiff component");
        return term(field === "1" ? "distance" : "-", ...a.xs[0].xs);
    }
    if (op === "zero") return term("0");
    if (op === "typemin") return term("MIN");
    if (op === "Integer" || op === "typeassert" || op === "%" && b?.op === "Int") return a!;
    return term(op, ...xs);
}

type Section = {first: number; end: number; outputs: string[]; live?: string[]};
export function lower(m: ReturnType<typeof method>, args: Term[], section?: Section): Term {
    check(args.length === m.argc, "arity at " + m.label);
    const slots = [term(""), term("self"), ...args];
    for (const name of section?.live ?? []) slots[m.slots.indexOf(name)] = term(name);
    const path = (at: number, slots: Term[], ssa: Term[]): Term => {
        function arg(s: string): Term {
            const ref = /^(slot|ssa) (\d+)$/.exec(s);
            if (ref) return (ref[1] === "slot" ? slots : ssa)[+ref[2]!] ?? stop("unbound " + s);
            const name = /^(?:global [01] '([^']+)'|lit \(sym '([^']+)'\))$/.exec(s);
            if (name) return term(name[1] ?? name[2]!);
            if (s === "static 1") return term("Int");
            const bits = /^lit \(bits (Int64|Bool) (\d+)\)$/.exec(s);
            if (bits) return term(bits[1] === "Bool" ? String(bits[2] === "1") : bits[2]!);
            return stop(m.label + " operand " + s);
        }
        for (let pc = at; pc < (section?.end ?? m.code.length + 1); pc++) {
            const row = m.code[pc - 1]!;
            if (row === "skip") continue;
            if (row.startsWith("newvar ")) { delete slots[Number(row.slice(7))]; continue; }
            if (row.startsWith("return (")) return arg(row.slice(8, -1));
            const jump = /^goto(?:ifnot \((.*)\))? (\d+)$/.exec(row);
            if (jump) {
                if (section) return stop("branch inside a straight stretch of " + m.label);
                const next = Number(jump[2]);
                check(next > pc, "back edge at " + m.label + " " + pc);
                const pred = jump[1] ? arg(jump[1]) : term("false");
                if (pred.op === "true") continue;
                if (pred.op === "false") { pc = next - 1; continue; }
                return term("if", pred, path(pc + 1, slots.slice(), ssa.slice()), path(next, slots, ssa));
            }
            const assign = /^(?:eval|assign (\d+)) \((.*)\)$/.exec(row) ?? stop(m.label + " " + row);
            const expr = assign[2]!;
            let val: Term;
            if (expr.startsWith("arg (")) val = arg(expr.slice(5, -1));
            else {
                const call = /^call \[ (.*) \]$/.exec(expr) ?? stop(m.label + " " + expr);
                const [f, ...xs] = call[1]!.split(", ").map(arg);
                val = simplify(f!.op, xs);
                if (val.op === "__throw_gcd_overflow" || val.op === "throw") return val;
            }
            ssa[pc] = val;
            if (assign[1]) slots[+assign[1]] = val;
        }
        if (section) return term("out", ...section.outputs.map(name => name.startsWith("%") ? ssa[Number(name.slice(1))]! : slots[m.slots.indexOf(name)] ?? stop("no slot " + name)));
        return stop("missing return in " + m.label);
    };
    return path(section?.first ?? 1, slots, []);
}
