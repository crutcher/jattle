# Move the code toward the spec

**Signal:** the goal is true, but a fact it needs comes from a library call whose contract the tactic
can't use. Typically the `ensures` is opaque or too weak, such as `to_vec`'s "as written", or
`Appends` where `++` is needed. Proving around it would take a helper with its own loop and invariant.

**Move:**
1. Change the code, not the proof: the spec is the contract, and the code's shape is free.
   - Branch inline instead of calling a helper that copies.
   - Pass the borrow on instead of a clone.
   - Return early so each path calls one function whose contract is plain.
   - Write a decision without short circuits (`|`, `&`) when the contract states a formula.
2. Shape the code's control flow like the spec's `cond`/`elim`, so each branch's facts line up with
   one case of the spec.
3. If a library contract really is missing, note it (an `upstream-rattle` candidate) and use a known
   bridge in the meantime (`equal_clones`, `equal_appends`, PITFALLS).

**Why it works:** every call adds its contract and nothing more. A path that makes no call has nothing
opaque to see through.

**Example:** #822. `reflect.rt`'s `heap_args` returned `vs.to_vec()` in the plain case, and `to_vec`'s
`ensures` gave `grind` nothing. The fix dropped the code's `heap_args`: `run_builtin` and
`named_call` branch inline, and the plain path calls `builtins::call` on `vs` itself. Two goals
became answers through the spec's lemmas.

**When it doesn't work:** the code can't avoid the call (for example, it must own a copy). Then prove
a small helper with a plain contract (`result ≡ xs.now`) once, and reuse it everywhere.
