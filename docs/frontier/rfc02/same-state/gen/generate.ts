// Run through check.ts. First compile each dependency once. The five
// trial functions, the judge and the two ends of the move share proofs.
import {readFileSync as read} from "node:fs"
import {graphProof} from "./graph"
import {matricesProof} from "./matrices"
import {tables} from "./tables"
import {save, finish, modules} from "./build"
import {reach, j, unit} from "./core"
import {compile, Node} from "./quote"
import {recordTag} from "./alphabet"
import {operations, laws, small} from "./laws"

const plan = [
  "Memory.memoryrefget_row", "Memory.memoryrefset_row", "TypeRows.apply_type_row",
  "Fields.new_row", "Calls.entered", "Choice.ours", "Step.does", "Step.outcome"
]
const graph = new Map<string, Node>()
const ends:number[] = []
recordTag(unit)
for (const s of plan) {
  const n = graph.size
  for (const k of reach([j(s)])) if (!graph.has(k)) graph.set(k, compile(k))
  console.log(s, graph.size - n, "more definitions")
  ends.push(graph.size)
}

small()
save("Ops", operations())
save("Laws", laws())
save("Tables", tables())
save("Matrices", matricesProof())
modules.push("pub mod Ops", "pub mod Laws", "pub mod Tables", "pub mod Matrices")
graphProof(plan, graph, ends)
save("Whole", read("proofs/Whole.antt", "utf8"))
modules.push("pub mod Whole")
finish()
