import { expand, recordShape } from "./objects";
import { thunks } from "./thunks";
// bun lower.ts IMAGE.antt ENTRY [INT64 ...] > image.bin
//
// Project export.jl's notation onto Compact.antt. This is a compiler for
// a subset, outside the theorem. In particular the source image can have
// other applicable methods. The decoder and interpreter see one ordinary
// function per selected specialization. Nothing here runs the program.

export type Row = [number, (number | bigint)?];
type Profile = { kind: number; statics: number[] };
type Method = Profile & { key: string; name: string; slots: number; ops: string[]; omitted: Set<number> };

const int32 = 15, int64 = 16, knownCount = 112; // julia.Known
const constructor32 = "(type (typ Int32))";

function parameters(...types: string[]) {
  return types.reduceRight((ps, t) => "(more (typ " + t + ") " + ps + ")", "empty");
}

// Each clause has a fixed argument profile, including the assignments to
// the binders in the original signature. The conversion path takes an
// Int64 through Type{Int32} and returns an Int32.
function specialize(key: string, ps: string, vars: string[], bounds: Map<string, string>, box?: string): Profile | undefined {
  if (key === constructor32) {
    const integers = "(union Bool (union Int128 (union Int16 (union Int32 (union Int64 (union Int8 (union UInt128 (union UInt16 (union UInt32 (union UInt64 UInt8))))))))))";
    if (!vars.length && (ps === parameters("OverflowSafe") || ps === parameters(integers)))
      return { kind: 1, statics: [] };
    return;
  }
  if (!vars.length) {
    if (ps === "empty") return { kind: 0, statics: [] };
    if (ps === parameters("Bool")) return { kind: 3, statics: [] };
    const vec = "Vector⟨Int64⟩";
    if (box && (ps === parameters(box, "Any") || ps === parameters(box, "Int64"))) return { kind: 6, statics: [] };
    if (ps === parameters(vec)) return { kind: 7, statics: [] };
    if (ps === parameters(vec, "Int64")) return { kind: 8, statics: [] };
    if (ps === parameters(vec, vec)) return { kind: 9, statics: [] };
    for (const t of ["Int64", "Any"]) {
      if (ps === parameters(t)) return { kind: 1, statics: [] };
      for (const u of ["Int64", "Any"])
        if (ps === parameters(t, u)) return { kind: 2, statics: [] };
    }
    return;
  }
  const [t, u] = vars.map(v => "(var " + v + ")");
  const type = "(type (typ " + t + "))", bound = bounds.get(vars[0]!);
  if (vars.length === 1 && t) {
    if (ps === parameters(t, t) && ["BitSigned", "BitInteger", "Number", "Any"].includes(bound ?? ""))
      return { kind: 2, statics: [int64] };
    if ((bound === "Any" || bound === "Number") && ps === parameters(type, bound))
      return { kind: 4, statics: [int32] };
    if (bound === "Any" && ps === parameters(type, t)) return { kind: 5, statics: [int32] };
  }
  if (vars.length === 2 && u && bound === "Any" && bounds.get(vars[1]!) === "Any" && ps === parameters(type, u))
    return { kind: 4, statics: [int32, int64] };
}

function routine(record: string, bounds: Map<string, string>, box?: string): Method | undefined {
  const header = /\n    name = (\S+); home = \d+; file = \S+; nargs = ([123]); isva = false; statics = \[(.*)\];/.exec(record);
  if (!header || !record.includes("; generator = none;") || !record.includes("; table = none;")) return;
  const vars = header[3]!.trim().split(", ").filter(Boolean);
  let sig = /\n  sig = (.*);/.exec(record)?.[1] ?? "";
  for (const v of vars) {
    const start = "every " + v + " (";
    if (!sig.startsWith(start) || !sig.endsWith(")")) return;
    sig = sig.slice(start.length, -1);
  }
  const tuple = /^named Tuple′ \(more \(typ (typeof⟨\S+|Type⟨Int32⟩|\(type \(typ Int32\)\))\) (.*)\)$/.exec(sig);
  if (!tuple) return;
  const key = tuple[1] === "Type⟨Int32⟩" ? constructor32 : tuple[1]!;
  const p = specialize(key, tuple[2]!, vars, bounds, box);
  if (!p || Number(header[2]) !== [1, 2, 3, 2, 3, 3, 3, 2, 3, 3][p.kind]) return;
  const parts = /\n    slots = \[\n([\s\S]*?) \];\n    code = \[\n([\s\S]*?)\n    \];/.exec(record);
  if (!parts) return;
  const slots = parts[1]!.trim().split(",").length;
  const ops = parts[2]!.split("\n").map((line, i) => {
    const op = /^      (.+?),?  -- (\d+)$/.exec(line);
    if (!op || Number(op[2]) !== i + 1) throw Error("Bad statement in " + header[1]);
    return op[1]!;
  });
  if (slots < Number(header[2])) throw Error("Missing slot in " + header[1]);
  return { ...p, key, name: header[1]!, slots, ops, omitted: new Set() };
}

// Keep declared methods with bodies. Choose the Int64 specialization
// over a disjoint Bool or Int32 argument list. If several remain, omit
// the function. A reference to it will become a stop.
function methodsOf(text: string, added: string[], bounds: Map<string, string>, box?: string) {
  const records = new Map<string, Method>();
  for (const m of text.matchAll(/^abbrev (\S+) : S\.Method\n(.+(?:\n.+)*)/gm)) {
    const body = routine(m[2]!, bounds, box);
    if (body) records.set(m[1]!, body);
  }
  const choices = new Map<string, Method[]>();
  for (const id of added) {
    const body = records.get(id);
    if (!body) continue;
    if (!choices.has(body.key)) choices.set(body.key, []);
    choices.get(body.key)!.push(body);
  }
  const kept: Method[] = [];
  for (const group of choices.values()) {
    const primary = group.filter(m => m.kind !== 3 && m.kind !== 5);
    const candidates = primary.length ? primary : group;
    if (candidates.length === 1) kept.push(candidates[0]!);
  }
  return kept;
}

// A direct constant or one unambiguous export. A binding of another
// kind shadows exports too. Unknown bindings have no value here.
function bindings(events: string) {
  const own = new Map<string, string | undefined>(), uses = new Map<string, string[]>(), exported = new Set<string>();
  const added: string[] = [];
  for (const line of events.split("\n").slice(2)) {
    const event = line.replace(/,?  -- .*/, "").trim();
    const [kind, mod, name] = event.split(" ", 3);
    if (!mod || !["adds", "means", "exports", "uses"].includes(kind!)) throw Error("Unknown event");
    if (kind === "adds") added.push(mod);
    if (!name) continue;
    const key = mod + " " + name;
    if (kind === "means") own.set(key, / \(constant \(some \((.*)\)\)\)$/.exec(event)?.[1]);
    if (kind === "exports") exported.add(key);
    if (kind === "uses") {
      if (!uses.has(mod)) uses.set(mod, []);
      uses.get(mod)!.push(name);
    }
  }
  function resolve(key: string) {
    if (own.has(key)) return own.get(key);
    const [mod, name] = key.split(" ");
    const sources = (uses.get(mod!) ?? []).map(m => m + " " + name).filter(k => exported.has(k));
    if (sources.length === 1) return own.get(sources[0]!);
  }
  return { added, resolve };
}

export function lower(text: string, name: string, args: bigint[], lift = true): {
  bytes: Uint8Array; methods: Method[]
} {
  const events = text.indexOf("\nevents = [\n"), decls = text.indexOf("\ndeclarations = [\n");
  if (decls < 0 || events < decls) throw Error("Expected an image from export.jl");
  const { added, resolve } = bindings(text.slice(events, text.indexOf("\n]", events)));
  const types = new Map<string, number>(), bounds = new Map<string, string>(), names = new Map<string, string>();
  // The printed identifiers replace punctuation and can have suffixes.
  // Match the entry by the actual Julia bytes instead.
  const wanted = Buffer.from(name).join(", ");
  let entryName: string | undefined;
  const aliases = /^(\S+) = (?:named (\d+) empty|tvar \(start \d+\) \S+ bottom (\S+)|\[ ([\d, ]+) \])$/gm;
  for (const m of text.slice(0, decls).matchAll(aliases)) {
    if (m[2]) types.set(m[1]!, Number(m[2]));
    else if (m[3]) bounds.set(m[1]!, m[3]);
    else {
      names.set(m[1]!, m[4]!);
      if (m[4] === wanted) entryName = m[1];
    }
  }
  const decl = text.slice(decls, text.indexOf("\n]", decls)).split("\n").slice(2);
  const shape = recordShape(decl);
  const methods = methodsOf(text.slice(decls, events), added, bounds, shape?.name);
  for (const m of methods) {
    const bytes = names.get(m.name);
    if (!bytes) throw Error("Missing method name " + m.name);
    m.name = Buffer.from(bytes.split(", ").map(Number)).toString();
  }
  // A top-level body has no self. Give it a fresh function in the compact
  // image. This freezes CodeInfo at import time and does not implement a C call.
  const lifted = new Map<number, number>();
  if (lift) for (const [id, body] of thunks(text)) {
    const key = "thunk#" + id;
    lifted.set(id, methods.length);
    // The foreign row would enter in the newest world. A normal call
    // inherits its caller's world, so install the newest one explicitly.
    // Renumber slots for self and statement positions for the prologue.
    const ops = ["latestworld", ...body.ops.map(op => op
      .replace(/\b(slot|assign|newvar|ssa|pop_exception) (\d+)/g, (_, k, n) => k + " " + (Number(n) + 1))
      .replace(/^(goto |enter |gotoifnot \(.*\) )(\d+)/, (_, p, n) => p + (Number(n) + 1)))];
    methods.push({ key, name: key, ops, omitted: new Set(), slots: body.slots + 1, kind: 0, statics: [] });
  }
  const ids = new Map(methods.map((m, i) => [m.key, i]));
  // A constant can name a function for which there is no matching body.
  // Its index is deliberately out of range, so the call will refuse.
  const missing = new Map<string, number>();
  function value(s?: string): Row | undefined {
    if (!s) return;
    if (s === "struct Nothing empty") return [9];
    const bits = /^bits (\S+) (\d+)$/.exec(s);
    if (bits) {
      const n = BigInt(bits[2]!);
      if (bits[1] === "Bool" && n <= 1n) return [1 + Number(n)];
      if (bits[1] === "Int32" && n < 1n << 32n) return [11, n];
      if (bits[1] === "Int64" && n < 1n << 64n) return [0, n];
      if (bits[1] === "IntrinsicFunction" && n < 1n << 64n) return [4, n];
    }
    const mod = /^def Module (\d+)$/.exec(s);
    if (mod) return [10, BigInt(mod[1]!)];
    const typ = /^typ (\S+)$/.exec(s);
    if (typ) {
      if (typ[1] === "Ref" || typ[1] === shape?.name) return [6, 115];
      const n = types.get(typ[1]!);
      if (n !== undefined && n < knownCount) return [6, n];
    }
    const fn = /^struct (\S+) empty$/.exec(s)?.[1];
    if (!fn) return;
    const d = decl[types.get(fn) ?? -1];
    if (d?.startsWith("  a_function ")) {
      if (ids.has(fn)) return [3, ids.get(fn)!];
      if (!missing.has(fn)) missing.set(fn, methods.length + missing.size);
      return [3, missing.get(fn)!];
    }
    switch (/^  a_builtin \S+ \d+ Builtin\.(\w+)/.exec(d ?? "")?.[1]) {
      case "egal": return [5];
      case "isa": return [7];
      case "typeassert": return [8];
      case "tuple": return [43];
    }
  }
  const entry = entryName && value(resolve("2 " + entryName));
  if (!entry || entry[0] !== 3)
    throw Error("No function bound to Main." + name);

  // Word rows can set up a global or a literal. Operand rows shift
  // left so the last one, two or three form the next expression.
  const symbols = new Map<string, number>();
  for (const m of methods) for (const op of m.ops) {
    const sym = /call \[ global 0 'declare_global', lit \(def Module 2\), lit \(sym (\S+)\)/.exec(op)?.[1];
    if (sym && !symbols.has(sym)) symbols.set(sym, symbols.size);
  }
  const rows: Row[] = [[13, entry[1]!]], globals = new Map<string, number>();
  for (const n of args) {
    if (BigInt.asIntN(64, n) !== n) throw Error("Argument outside Int64");
    rows.push([0, BigInt.asUintN(64, n)], [14]);
  }
  for (const m of methods) {
    m.ops = expand(m.ops, resolve, shape);
    function known(s: string): Row | undefined {
      if (s.startsWith("global ")) return value(resolve(s.slice(7)));
      const literal = /^lit \((.*)\)$/.exec(s);
      if (literal) return value(literal[1]);
      const index = /^static (\d+)$/.exec(s)?.[1];
      const ty = index && m.statics[Number(index) - 1];
      if (ty) return [6, ty];
    }
    function operand(s: string, callee = false): Row[] | undefined {
      const reg = /^(slot|ssa) (\d+)$/.exec(s);
      let v = known(s);
      // The constructor gets an ordinary function slot. Keep the type
      // value in other positions, including typeassert and isa.
      if (callee && reg?.[1] === "ssa") {
        const producer = m.ops[Number(reg[2]) - 1] ?? "";
        const source = /^eval \(arg \((.+)\)\)$/.exec(producer)?.[1];
        if (source) v = known(source);
      }
      if (callee && v?.[0] === 6 && v[1] === int32) {
        const id = ids.get(constructor32);
        return id === undefined ? undefined : [[3, id], [16]];
      }
      if (reg) return [[reg[1] === "slot" ? 17 : 18, Number(reg[2])]];
      if (v) return [v, [16]];
    }
    function rhs(s: string): Row[] | undefined {
      // Names are local to this image and disjoint from empty-name constants.
      const declaration = /^call \[ global 0 'declare_global', lit \(def Module 2\), lit \(sym (\S+)\), lit \(bits Bool ([01])\) \]$/.exec(s);
      if (declaration && resolve("0 'declare_global'") === "struct typeof⟨declare_global⟩ empty") {
        const sym = declaration[1]!;
        if (!symbols.has(sym)) symbols.set(sym, symbols.size);
        const id = symbols.get(sym)!;
        if (id < 256) return [[40 + Number(declaration[2]), id]];
      }
      // Dynamic bindings and module properties.
      const query = /^call \[ global 0 'get_binding_type', lit \(def Module 2\), lit \(sym (\S+)\) \]$/.exec(s);
      if (query && resolve("0 'get_binding_type'") === "struct typeof⟨get_binding_type⟩ empty") {
        const id = symbols.get(query[1]!);
        if (id !== undefined && id < 256) return [[44, id]];
      }
      const store = /^call \[ global 0 'setglobal!', lit \(def Module 2\), lit \(sym (\S+)\), (.*) \]$/.exec(s);
      if (store && resolve("0 'setglobal!'") === "struct typeof⟨setglobal!⟩ empty") {
        const id = symbols.get(store[1]!), arg = operand(store[2]!);
        if (id !== undefined && id < 256 && arg) return [...arg, [45, id]];
      }
      // Only project a property of a known module if it is a constant.
      const property = /^call \[ global 1 'getproperty', ssa (\d+), lit \(sym (\S+)\) \]$/.exec(s);
      if (property && resolve("1 'getproperty'") === "struct typeof⟨getproperty⟩ empty") {
        const producer = m.ops[Number(property[1]) - 1] ?? "";
        const source = /^eval \(arg \((.*)\)\)$/.exec(producer)?.[1];
        const mod = source && known(source);
        if (mod && mod[0] === 10) {
          const name = "global " + mod[1] + " " + property[2];
          if (known(name)) return rhs("arg (" + name + ")");
        }
      }
      const object = /^object (3[3-9]|4[89]|5[01]) \[ (.*) \]$/.exec(s);
      if (object) {
        const rows: Row[] = [];
        for (const arg of object[2]!.split(", ")) {
          const v = operand(arg);
          if (!v) return;
          rows.push(...v);
        }
        return [...rows, [Number(object[1])]];
      }
      const thunk = /^ccall .*\(entry Foreign\.jl_eval_thunk\).*lit \(ref CodeInfo \(start (\d+)\)\)/.exec(s);
      if (thunk) {
        const id = lifted.get(Number(thunk[1]));
        if (id !== undefined) return [[3, id], [16], [21]];
      }
      const read = /^arg \((.*)\)$/.exec(s)?.[1];
      if (read?.startsWith("global ")) {
        const id = read.startsWith("global 2 ") ? symbols.get(read.slice(9)) : undefined;
        if (id !== undefined && id < 256) return [[46, id]];
        const v = known(read);
        if (!v) return;
        if (!globals.has(read)) {
          globals.set(read, globals.size);
          rows.push(v, [12]);
        }
        return [[20, globals.get(read)!]];
      }
      if (read) {
        const src = operand(read);
        if (src) return [...src, [19]];
      }
      const call = /^call \[ (.*) \]$/.exec(s)?.[1]?.split(", ");
      if (!call || call.length > 3) return;
      const result: Row[] = [];
      for (const [i, a] of call.entries()) {
        const src = operand(a, i === 0);
        if (!src) return;
        result.push(...src);
      }
      return [...result, [20 + call.length]];
    }
    function statement(s: string): Row[] | undefined {
      if (s === "skip") return [[30]];
      if (s === "latestworld") return [[42]];
      if (s === "leave 1") return [[47]];
      const branch = /^(goto (\d+)|enter (\d+) none)$/.exec(s);
      if (branch) return branch[2] ? [[26, Number(branch[2])]] : [[29, Number(branch[3])]];
      const test = /^(?:return \((.+)\)|gotoifnot \((.+)\) (\d+))$/.exec(s);
      if (test) {
        const src = operand(test[1] ?? test[2]!);
        if (src) return [...src, test[1] ? [28] : [27, Number(test[3])]];
      }
      const update = /^(?:eval|assign (\d+)) \((.*)\)$/.exec(s);
      if (update) {
        const expr = rhs(update[2]!);
        if (expr) return [...expr, update[1] ? [25, Number(update[1])] : [24]];
      }
    }
    for (let i = 0; i < m.slots; i++) rows.push([15]);
    for (const [i, op] of m.ops.entries()) {
      const encoded = statement(op);
      if (encoded) rows.push(...encoded);
      else {
        m.omitted.add(i + 1);
        rows.push([31]);
      }
    }
    rows.push([32, m.kind]);
  }
  return { bytes: pack(rows), methods };
}

export function pack(rows: Row[]) {
  const bytes = new Uint8Array(rows.length * 9), view = new DataView(bytes.buffer);
  for (const [i, [tag, n]] of rows.entries()) {
    bytes[i * 9] = tag;
    const x = BigInt(n ?? 0);
    if ((typeof n === "number" && !Number.isSafeInteger(n)) || BigInt.asUintN(64, x) !== x)
      throw Error("Operand outside the image format");
    view.setBigUint64(i * 9 + 1, x, true);
  }
  return bytes;
}

if (import.meta.main) {
  const [path, name, ...args] = Bun.argv.slice(2);
  if (!path || !name) throw Error("Usage: bun lower.ts IMAGE.antt ENTRY [INT64 ...]");
  const result = lower(await Bun.file(path).text(), name, args.map(BigInt));
  await Bun.write(Bun.stdout, result.bytes);
}
