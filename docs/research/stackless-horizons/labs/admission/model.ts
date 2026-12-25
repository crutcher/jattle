/**
 * X3's bounded request/resume admission experiment; not a Julia interpreter.
 * Usage: taskset -c 2 timeout 25s bun docs/research/stackless-horizons/labs/admission/model.ts
 * The trusted witness checker executes a closed store-operation language and charges its operations.
 */
import { readFileSync } from "node:fs";

type Frame = { value: number; world: number; exception_root: number };
type Logical = { active: Frame; caller: Frame; pending: number; deliveries: number };
type Reply = { id: number; answer: number };
type Expr = { slot: number } | { constant: number };
type Op =
  | { op: "answer"; slot: number }
  | { op: "zero"; slot: number }
  | { op: "increment"; slot: number }
  | { op: "constant"; slot: number; value: number };
type Variant = "packed" | "history" | "refuses" | "stutters" | "drops-root" | "wrong-world" | "double-reply";
type Decoder = { kind: "fields"; plan: Expr[] } | { kind: "replay" };
type Candidate = { decoder: Decoder; turn: "run" | "refuse" | "stutter" | "record"; ops: Op[] };
type Fixture = { name: string; variant: Variant; initial: Logical; replies: Reply[]; rejected: string[]; claimed_work?: number; claimed_moves?: number };
type Clauses = { structural: boolean; entry: boolean; safety: boolean; progress: boolean; roots: boolean; worlds: boolean; reply_once: boolean; work: boolean; evidence: boolean };

const MAX_SCALAR = 65_535;
const variants = new Set<string>(["packed", "history", "refuses", "stutters", "drops-root", "wrong-world", "double-reply"]);
const fields = [3, 2, 5, 4, 6, 1, 0, 7];
const ordinary: Op[] = [{ op: "answer", slot: 3 }, { op: "zero", slot: 0 }, { op: "increment", slot: 7 }];

function record(value: unknown): Record<string, unknown> {
  if (value === null || typeof value !== "object" || Array.isArray(value)) throw new Error("expected a plain JSON object");
  return value as Record<string, unknown>;
}
function scalar(value: unknown): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < 0 || value > MAX_SCALAR) throw new Error("scalar outside the declared 16-bit input domain");
  return value;
}
function frame(value: unknown): Frame {
  const r = record(value);
  return { value: scalar(r.value), world: scalar(r.world), exception_root: scalar(r.exception_root) };
}
function logical(value: unknown): Logical {
  const r = record(value);
  return { active: frame(r.active), caller: frame(r.caller), pending: scalar(r.pending), deliveries: scalar(r.deliveries) };
}
function parse_fixture(value: unknown): Fixture {
  const r = record(value);
  if (typeof r.name !== "string" || typeof r.variant !== "string" || !variants.has(r.variant)) throw new Error("unknown fixture name or candidate");
  if (!Array.isArray(r.replies) || r.replies.length < 1 || r.replies.length > 2) throw new Error("a fixture needs one or two replies");
  if (!Array.isArray(r.rejected) || !r.rejected.every((x) => typeof x === "string")) throw new Error("missing expected clause failures");
  const result: Fixture = {
    name: r.name, variant: r.variant as Variant, initial: logical(r.initial), rejected: r.rejected as string[],
    replies: r.replies.map((x: unknown) => { const q = record(x); return { id: scalar(q.id), answer: scalar(q.answer) }; }),
  };
  if (result.initial.pending === 0 || result.initial.deliveries > MAX_SCALAR - 4) throw new Error("fixture starts outside the waiting-boundary domain");
  if (r.claimed_work !== undefined) result.claimed_work = scalar(r.claimed_work);
  if (r.claimed_moves !== undefined) result.claimed_moves = scalar(r.claimed_moves);
  return result;
}

class Meter {
  work = 0;
  charge(n: number): void { this.work += n; }
}
function cell(slots: number[], index: number): number {
  if (!Number.isInteger(index) || index < 0 || index >= 8 || slots.length !== 8) throw new Error("invalid physical cell");
  const value = slots[index];
  if (value === undefined) throw new Error("missing physical cell");
  return value;
}
function encode(s: Logical, meter: Meter): number[] {
  meter.charge(8); // eight emitted cells; all input scalars have a bounded representation
  return [s.pending, s.caller.exception_root, s.active.world, s.active.value, s.caller.value, s.active.exception_root, s.caller.world, s.deliveries];
}
function schema(variant: Variant): Expr[] {
  return fields.map((slot, i) => variant === "drops-root" && i === 5 ? { constant: 0 } : { slot });
}
function reconstruct(plan: Expr[], slots: number[], meter: Meter): Logical {
  if (plan.length !== 8) throw new Error("reconstruction must provide all eight logical fields");
  const values = plan.map((e) => {
    meter.charge(2); // expression selection plus emitted field, as in Reconstruction.antt
    return "slot" in e ? cell(slots, e.slot) : e.constant;
  });
  meter.charge(3); // the two logical frame records and their enclosing record
  return {
    active: { value: cell(values, 0), world: cell(values, 1), exception_root: cell(values, 2) },
    caller: { value: cell(values, 3), world: cell(values, 4), exception_root: cell(values, 5) },
    pending: cell(values, 6), deliveries: cell(values, 7),
  };
}
function reference(s: Logical, reply: Reply): { state: Logical; accepted: boolean } {
  if (s.pending === 0 || reply.id !== s.pending) return { state: s, accepted: false };
  return { state: { ...s, active: { ...s.active, value: reply.answer }, pending: 0, deliveries: s.deliveries + 1 }, accepted: true };
}
function same(a: Logical, b: Logical): boolean { return JSON.stringify(a) === JSON.stringify(b); }
function roots(a: Logical, b: Logical): boolean {
  return a.active.exception_root === b.active.exception_root && a.caller.exception_root === b.caller.exception_root;
}
function worlds(a: Logical, b: Logical): boolean { return a.active.world === b.active.world && a.caller.world === b.caller.world; }

function program(variant: Variant): Op[] {
  if (variant === "refuses" || variant === "stutters") return [];
  if (variant === "wrong-world") return [...ordinary, { op: "constant", slot: 2, value: 999 }];
  if (variant === "double-reply") return [...ordinary, { op: "increment", slot: 7 }];
  return ordinary;
}
function op_cost(op: Op): number { return op.op === "increment" ? 3 : 2; }
function candidate(variant: Variant): Candidate {
  return {
    decoder: variant === "history" ? { kind: "replay" } : { kind: "fields", plan: schema(variant) },
    turn: variant === "history" ? "record" : variant === "refuses" ? "refuse" : variant === "stutters" ? "stutter" : "run",
    ops: program(variant),
  };
}
function turn(slots: number[], reply: Reply, mode: Candidate["turn"], ops: Op[], meter: Meter): number[] {
  meter.charge(8); // copy all eight physical cells, including writes into the new array
  const next = slots.slice();
  meter.charge(2); // read pending and compare the bounded request id
  if (cell(slots, 0) === 0 || cell(slots, 0) !== reply.id || mode === "refuse" || mode === "stutter") return next;
  for (const op of ops) {
    meter.charge(op_cost(op));
    if (op.op === "increment") next[op.slot] = cell(next, op.slot) + 1;
    else if (op.op === "answer") next[op.slot] = reply.answer;
    else if (op.op === "zero") next[op.slot] = 0;
    else next[op.slot] = op.value;
  }
  return next;
}

/** Bounded executable evidence. This function is inspected/tested TypeScript, not extracted AnTT. */
export function check_fixture(f: Fixture) {
  const meter = new Meter();
  const engine = candidate(f.variant);
  const plan = engine.decoder.kind === "fields" ? engine.decoder.plan : schema("packed");
  const ops = engine.ops;
  let slots = encode(f.initial, meter);
  let ref = f.initial;
  let decoded = reconstruct(plan, slots, meter);
  let observed_moves = 0;
  const history: Reply[] = [];
  const clauses: Clauses = {
    structural: engine.decoder.kind === "fields", entry: same(decoded, ref), safety: true, progress: true,
    roots: roots(decoded, ref), worlds: worlds(decoded, ref), reply_once: true, work: true, evidence: true,
  };
  for (const reply of f.replies) {
    const next_ref = reference(ref, reply);
    if (engine.decoder.kind === "replay") {
      // Deliberately inadmissible negative control: the apparent engine only records input.
      // Diagnostic decoding then executes the reference again. Never called by structural decode.
      history.push(reply);
      decoded = f.initial;
      for (const old of history) decoded = reference(decoded, old).state;
    } else {
      slots = turn(slots, reply, engine.turn, ops, meter);
      decoded = reconstruct(plan, slots, meter);
    }
    const matches_after = same(decoded, next_ref.state);
    // Weak safety permits zero reference moves; progress is a separate, non-vacuous obligation.
    clauses.safety &&= same(decoded, ref) || matches_after;
    clauses.progress &&= !next_ref.accepted || matches_after;
    clauses.roots &&= roots(decoded, ref);
    clauses.worlds &&= worlds(decoded, ref);
    clauses.reply_once &&= decoded.deliveries === next_ref.state.deliveries && decoded.pending === next_ref.state.pending;
    if (next_ref.accepted && matches_after) observed_moves++;
    ref = next_ref.state;
  }
  // Derived from this evaluator's closed operations, not from candidate evidence.
  const derived_bound = 27 + f.replies.length * (29 + ops.reduce((n, op) => n + op_cost(op), 0));
  clauses.work = clauses.structural && meter.work <= derived_bound;
  if (f.claimed_work !== undefined) clauses.evidence &&= f.claimed_work >= meter.work && clauses.structural;
  if (f.claimed_moves !== undefined) clauses.evidence &&= f.claimed_moves === observed_moves;
  const rejected = Object.entries(clauses).filter(([, holds]) => !holds).map(([name]) => name).sort();
  return {
    name: f.name, admitted: rejected.length === 0, clauses, rejected,
    measured_model_work: clauses.structural ? meter.work : null,
    derived_model_bound: clauses.structural ? derived_bound : null,
    observed_reference_moves: observed_moves,
    expectation_met: JSON.stringify(rejected) === JSON.stringify([...f.rejected].sort()),
  };
}

export function run_fixtures() {
  const raw: unknown = JSON.parse(readFileSync(new URL("./fixtures/cases.json", import.meta.url), "utf8"));
  if (!Array.isArray(raw) || raw.length > 32) throw new Error("fixture corpus exceeds the bounded experiment");
  return raw.map((value: unknown) => check_fixture(parse_fixture(value)));
}

if (import.meta.main) {
  try {
    const results = run_fixtures();
    console.log(JSON.stringify({ scope: "one bounded reply boundary; model evidence only", results }, null, 2));
    process.exit(results.every((r) => r.expectation_met) ? 0 : 1);
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exit(1);
  }
}
