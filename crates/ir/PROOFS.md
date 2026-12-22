# ir: proof ledger

What `ir` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `ir.well_formed` | `well_formed` is the IR's well-formedness predicate | proved: `well_formed` | |
| `ir.blocks` | `block_ranges` cuts the code into basic blocks, a partition, as Julia's `compute_basic_blocks` | proved: `block_ranges` | |
| `ir.blocks-julia` | the blocks are Julia 1.14's | checked: `cuts_basic_blocks_as_julia_does` | |
| `ir.numbered` | `numbered` gives the code lowering makes, its labels and temporaries numbered | proved: `numbered` | |
| `ir.avoiding` | `avoiding` is `specs.avoiding`: the statements reachable from the entry without passing `j` | proved: `avoiding` | |
| `ir.ssa_ok` | `ssa_ok` is `specs.ssa_ok`: an SSA use of an earlier statement that has a value and dominates the use | proved: `ssa_ok` | `ir.avoiding` |
| `ir.avoiding-sound` | every mark of `specs.avoiding code j` is a statement that a path from the entry reaches without passing `j` (`Reach`) | proved: `avoiding-sound` | |
| `ir.dominates-paths` | `specs.dominates` is dominance over paths: every path from the entry to `i` passes `j` | open: #364 | `ir.avoiding-sound` |
