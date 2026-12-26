// Read the zero-argument top-level bodies that export.jl left in the
// initial heap. The caller decides how to project a jl_eval_thunk call.
// This reader never evaluates an expression or changes the heap. The
// definition reads the heap at the call, which can give different code.
//
// The output uses the spelling of export.jl and the operand numbers of
// Code.antt. These bodies have no self slot. An unsupported statement
// keeps its place as "stop ...". A missing body must stop at the call.

type Body = { slots: number; ops: string[] };
type ObjectRow = { type: string; cells: string[] };
class Unsupported extends Error {}

function need<T>(value: T | undefined, why: string): T {
  if (value === undefined) throw new Unsupported(why);
  return value;
}

// Split one application into its head and arguments. Parenthesized
// arguments remain whole. Punctuation in exported names is escaped.
function parts(term: string): string[] {
  const fields: string[] = [];
  let start = 0, depth = 0;
  for (let i = 0; i <= term.length; i++) {
    if (term[i] === "(") depth++;
    if (term[i] === ")") depth--;
    if (depth === 0 && (i === term.length || term[i] === " ")) {
      fields.push(term[start] === "(" ? term.slice(start + 1, i - 1) : term.slice(start, i));
      start = i + 1;
    }
  }
  if (depth !== 0) throw new Unsupported("malformed term");
  return fields;
}

function number(s: string): number {
  const n = Number(s);
  if (!Number.isSafeInteger(n) || n < 0) throw new Unsupported("index out of range");
  return n;
}

function bits(term: string): number {
  return number(need(/^bits \S+ (\d+)$/.exec(term)?.[1], "expected bits"));
}

// A structure uses a chain of more/gap constructors. Code.antt only
// inspects the first two fields of any such value here.
function field(term: string, i = 0): string | undefined {
  const [kind, , vs] = parts(term);
  if (kind !== "struct" || !vs) return;
  const [, ...args] = parts(vs);
  if (!vs.startsWith("more ")) return;
  if (!i) return args[0];
  const rest = args[1] && parts(args[1]);
  if (rest && rest[0] === "more") return rest[1];
}

function first(term: string) { return need(field(term), "empty field"); }
function second(term: string) { return need(field(term, 1), "empty second field"); }

function start(term: string): number {
  return number(need(/^start (\d+)$/.exec(term)?.[1], "reference outside the image"));
}

function symbol(term: string) {
  return need(/^sym (\S+)$/.exec(term)?.[1], "expected symbol");
}

const metadata = new Set(["meta", "inbounds", "loopinfo", "gc_preserve_end", "code_coverage_effect", "aliasscope", "popaliasscope"]);

export function thunks(text: string): Map<number, Body> {
  const result = new Map<number, Body>();
  const ids = new Set<number>();
  for (const call of text.matchAll(/\(entry Foreign\.jl_eval_thunk\).*?lit \(ref CodeInfo \(start (\d+)\)\)/g))
    ids.add(number(call[1]!));
  if (!ids.size) return result;
  const fields = /^  record \{ name = 'CodeInfo'; .*?fields = \[ (.*?) \];/m.exec(text)?.[1]?.split(", ");
  if (!fields) return result;

  // Heap values have no lists inside them. export.jl spells a comma
  // inside an identifier as ‚, so only the cells are comma-separated.
  const heap = new Map<number, ObjectRow>();
  const begin = text.indexOf("\nobjects = [\n");
  if (begin < 0) return result;
  const objects = text.slice(begin, text.indexOf("\n]", begin));
  const row = /^  \(start (\d+), record \{ type = (.*?); at = .*?; bytes = \d+; cells = \[(.*?)\] \}\),?  -- /gm;
  for (const m of objects.matchAll(row)) {
    const cells = m[3]!.trim();
    heap.set(number(m[1]!), { type: m[2]!, cells: cells ? cells.split(", ") : [] });
  }
  function get(id: number) { return need(heap.get(id), "missing object"); }
  function value(cell: string) { return need(/^some \((.*)\)$/.exec(cell)?.[1], "hole in code"); }
  function cell(obj: ObjectRow, n: number) { return value(need(obj.cells[n], "missing field")); }

  // items and values in definition/src/Code.antt. Respect a displaced
  // MemoryRef and the vector's length, independent of capacity.
  function items(ref: string): string[] {
    const [tag, , r] = parts(ref);
    if (tag !== "ref" || !r) throw new Unsupported("expected vector");
    const v = get(start(r));
    const [op, , mem, offset] = parts(cell(v, 0));
    if (op !== "item" || !mem || !offset) throw new Unsupported("missing MemoryRef");
    const length = bits(first(cell(v, 1))), at = number(offset);
    if (length === 0) return [];
    const cells = get(start(mem)).cells;
    if (at + length > cells.length) throw new Unsupported("short Memory");
    return cells.slice(at, at + length).map(value);
  }
  function expression(v: string) {
    const id = need(/^ref Expr \(start (\d+)\)$/.exec(v)?.[1], "expected expression");
    const obj = get(number(id));
    const head = need(/^'([^']+)'$/.exec(symbol(cell(obj, 0)))?.[1], "unrecognized head");
    return { head, args: items(cell(obj, 1)) };
  }
  function arg(v: string): string {
    if (v.startsWith("struct SSAValue ")) return "ssa " + bits(first(v));
    if (v.startsWith("struct SlotNumber ") || v.startsWith("struct Argument ")) return "slot " + bits(first(v));
    if (v.startsWith("struct GlobalRef ")) {
      const mod = need(/^def Module (\d+)$/.exec(first(v))?.[1], "malformed GlobalRef");
      return "global " + mod + " " + symbol(second(v));
    }
    if (v.startsWith("struct QuoteNode ")) return "lit (" + first(v) + ")";
    if (v.startsWith("ref Expr ")) {
      const { head, args } = expression(v);
      if (head === "static_parameter" && args.length === 1) return "static " + bits(args[0]!);
      throw new Unsupported("nested " + head);
    }
    return "lit (" + v + ")";
  }
  function rhs(v: string): string {
    if (!v.startsWith("ref Expr ")) return "(arg (" + arg(v) + "))";
    const { head, args } = expression(v);
    const one = () => "(" + arg(need(args[0], "missing argument")) + ")";
    switch (head) {
      case "call": case "new": case "cfunction": case "gc_preserve_begin": case "new_opaque_closure": {
        const op = head === "gc_preserve_begin" ? "preserve" : head === "new_opaque_closure" ? "closure" : head;
        return "(" + op + (args.length ? " [ " + args.map(arg).join(", ") + " ]" : " []") + ")";
      }
      case "splatnew": return "(splatnew " + one() + " (" + arg(need(args[1], "missing fields")) + "))";
      case "isdefined": case "copyast": return "(" + head + " " + one() + ")";
      case "the_exception": case "boundscheck": return head;
      case "static_parameter": return "(arg (" + arg(v) + "))";
      default: throw new Unsupported(head);
    }
  }
  function statement(v: string): string {
    if (v.startsWith("struct GotoNode ")) return "goto " + bits(first(v));
    if (v.startsWith("struct GotoIfNot ")) return "gotoifnot (" + arg(first(v)) + ") " + bits(second(v));
    if (v.startsWith("struct ReturnNode ")) return "return (" + arg(first(v)) + ")";
    if (v.startsWith("struct NewvarNode ")) return "newvar " + bits(first(first(v)));
    if (v.startsWith("struct LineNumberNode ")) return "skip";
    if (v.startsWith("struct EnterNode ")) {
      const scope = field(v, 1);
      return "enter " + bits(first(v)) + (scope ? " (some (" + arg(scope) + "))" : " none");
    }
    if (v.startsWith("ref Expr ")) {
      const { head, args } = expression(v);
      if (metadata.has(head)) return "skip";
      switch (head) {
        case "=": return "assign " + bits(first(need(args[0], "missing slot"))) + " " + rhs(need(args[1], "missing rhs"));
        case "leave": return "leave " + args.filter(a => !a.startsWith("struct Nothing ")).length;
        case "pop_exception": return "pop_exception " + bits(first(need(args[0], "missing exception")));
        case "latestworld": return head;
      }
    }
    return "eval " + rhs(v);
  }
  for (const id of ids) {
    try {
      const info = get(id);
      const read = (name: string) => cell(info, fields.indexOf("'" + name + "'"));
      if (info.type !== "CodeInfo" || bits(read("nargs")) !== 0 || bits(read("isva")) !== 0) continue;
      const slots = items(read("slotnames")).length;
      const ops = items(read("code")).map(v => {
        try { return statement(v); }
        catch (e) {
          if (e instanceof Unsupported) return "stop " + e.message;
          throw e;
        }
      });
      result.set(id, { slots, ops });
    } catch (e) {
      // No valid body can be formed. The caller refuses this call.
      if (!(e instanceof Unsupported)) throw e;
    }
  }
  return result;
}
