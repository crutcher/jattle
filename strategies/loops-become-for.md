# Loops become `for`

**Signal:** a test body or test helper is `#[partial]`, or `ladder.ts strict` gives it back, because
of a `while` loop, a `while let` over a worklist, or a recursion, in test code. Test-only functions
can't be given a measure or a size (`crate.needs` doesn't list them), so these can't be shown to end
as written. A closure used in the body that lacks `total_if { ⊤ }` gives the same signal.

**Move**, in order:
1. **A whole-value check in place of the loop.** A loop that compares element by element is one
   check: `l.offsets.as_slice() == offs` (`==` on slices is proved).
2. **`for` over a range or a slice.** `while i < n { …; i += 1 }` is `for i in 0..n { … }`. If the
   index is read after the loop, count what was done instead (`done = done.saturating_add(1)`).
3. **A stack for a tree.** A recursion becomes a stack of what is left to do, popped inside
   `for _ in 0..STEPS`, with `STEPS` far above any test's need. Keep the text the same, and say
   what happens past the bound.
4. **Closures:** give each one its return type and `total_if { ⊤ }`
   (`|m: bool| -> Stmt total_if { ⊤ } { … }`).

Then run `bun tools/typescript/src/ladder.ts unmark-partial CRATE` and `ladder.ts strict CRATE`. Each
keeps every check, and gives back what still doesn't prove.

**Why it works:** a `for` over a range or slice ends by its iterator's own contract, so it needs no
measure. A test function can have one of those, but not a measure of its own.

**Example:** #1156 to #1159, and `eval`'s closures after them (#1068): `types`' `is` (a whole-value check) and `fast_agrees` (`for`),
`normalize`'s `nfc_samples` (`for`, counting), `lower`'s `sexp` (a stack over a bounded `for`), and the
closures in `ir`'s and `eval`'s tests. Together, 30 bodies became strict.

**When it doesn't work:** the loop's bound isn't in the code (a fixpoint, a search). Then the
function belongs in the library, outside `#[cfg(test)]`, where it can be given a measure
(docs/PITFALLS.md, "A test function's goals can't be answered in `proofs/`"), or the body stays
partial with its reason.
