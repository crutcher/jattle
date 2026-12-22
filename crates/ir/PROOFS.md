# ir: proof ledger

What `ir` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `ir.well_formed` | `well_formed` is the IR's well-formedness predicate | proved: `well_formed` | |
| `ir.blocks` | `block_ranges` cuts the code into basic blocks, a partition, as Julia's `compute_basic_blocks` | proved: `block_ranges` | |
| `ir.blocks-julia` | the blocks are Julia 1.14's | checked: `cuts_basic_blocks_as_julia_does` | |
| `ir.numbered` | `numbered` gives the code lowering makes, its labels and temporaries numbered | proved: `numbered` | |
