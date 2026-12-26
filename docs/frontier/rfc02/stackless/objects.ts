// The compact image has one kind of mutable box and one kind of memory.
// Choose at most one user record so that two record types cannot alias
// merely because they have the same shape.
export function recordShape(declarations: string[]) {
  const pairs = declarations.flatMap(line => {
    const m = /^  record \{ name = \S+; home = 2; params = \[\]; super = some Any; fields = \[ (\S+) \]; types = \[ Int64 \]; consts = \[\]; atomics = \[\]; kind = mutable 1; builtin = none \},?  -- \d+ (\S+)$/.exec(line);
    return m ? [{ name: m[2]!, field: m[1]! }] : [];
  });
  return pairs.length === 1 ? pairs[0] : undefined;
}

// Translate calls to a few Base operations into explicit object operations.
// Ref and the selected record share a representation. This assumes ordinary
// Base behaviour. For example, it does not support overloaded getproperty.
export function expand(ops: string[], resolve: (binding: string) => string | undefined,
    shape: ReturnType<typeof recordShape>) {
  const live = new Set<number>();
  for (const op of ops) for (const use of op.matchAll(/\bssa (\d+)/g)) live.add(Number(use[1]));

  function translated(op: string, index: number): string[] {
    const call = /^(eval|assign \d+) \(call \[ (.*) \]\)$/.exec(op);
    if (!call) return [op];
    const [callee, ...args] = call[2]!.split(", ");
    const producer = /^ssa (\d+)$/.exec(callee!);
    const src = producer ? /^eval \(arg \((.*)\)\)$/.exec(ops[+producer[1]! - 1] ?? "")?.[1] : callee;
    if (!src?.startsWith("global ")) return [op];
    const head = resolve(src.slice(7));
    if (!head) return [op];
    const end = call[1]!, unused = end === "eval" && !live.has(index + 1);
    const [x, y, z] = args;
    function emit(tag: number, values: string[], prefix = end) {
      return prefix + " (object " + tag + " [ " + values.join(", ") + " ])";
    }
    if (x && !y && head === "typ Ref") return [emit(49, [x])];
    if (x && !y && shape && head === "typ " + shape.name) return [emit(33, [x])];
    if (head === "struct typeof⟨vect⟩ empty" && args.length && args.every(v => /^lit \(bits Int64 \d+\)$/.test(v))) {
      const seq = [emit(36, ["lit (bits Int64 " + args.length + ")"], "eval")];
      for (const [i, v] of args.entries()) {
        seq.push(emit(37, ["local 0", "lit (bits Int64 " + (i + 1) + ")"], "eval"));
        seq.push(emit(39, ["local " + (seq.length - 1), v], "eval"));
      }
      return [...seq, end + " (arg (local 0))"];
    }
    if (!x || args.length > 3) return [op];
    if (head === "struct typeof⟨length⟩ empty" && !y) return [emit(48, [x])];
    if (shape && y === "lit (sym " + shape.field + ")") {
      if (head === "struct typeof⟨getproperty⟩ empty" && !z) return [emit(34, [x])];
      if (head === "struct typeof⟨setproperty!⟩ empty" && z && unused) return [emit(35, [x, z])];
    }
    if (head === "struct typeof⟨getindex⟩ empty" && !z) {
      if (!y) return [emit(50, [x])];
      return [emit(37, [x, y], "eval"), emit(38, ["local 0"])];
    }
    if (head === "struct typeof⟨setindex!⟩ empty" && y && unused) {
      if (!z) return [emit(51, [x, y])];
      return [emit(37, [x, z], "eval"), emit(39, ["local 0", y])];
    }
    return [op];
  }

  // Branches target the first operation. Other instructions consume the
  // last result. Local numbers are offsets into the current expansion.
  const groups = ops.map(translated), ends = [0];
  for (const group of groups) ends.push(ends.at(-1)! + group.length);
  if (ends.at(-1) === ops.length) return groups.flat();
  return groups.flatMap((group, i) => group.map(op => op
    .replace(/\bssa (\d+)/g, (_, n) => "ssa " + (ends[+n] ?? 0))
    .replace(/\blocal (\d+)/g, (_, n) => "ssa " + (ends[i]! + 1 + Number(n)))
    .replace(/^(goto |enter |gotoifnot \(.*\) )(\d+)/, (_, p, n) => p + ((ends[+n - 1] ?? -1) + 1))));
}
