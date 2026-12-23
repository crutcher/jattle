# Check before proving

**Signal:** the claim is right, but the proof would cost far more than it is worth now. A typical case
is an invariant that every one of hundreds of functions would have to carry, through a positional
relation that needs inversion lemmas.

**Move:**
1. Write the claim as a decidable spec function (`aligned : List Node → List Token → Bool`), in the
   simplest form that still says something.
2. Implement it in Rattle, proved equal to the spec. That proof is cheap: a loop, an invariant, and a
   fold-shaped spec.
3. Run it on every input the difftest generates. The oracle's answer is the constant `1`, since Julia
   satisfies the claim by construction.
4. [Distrust the pass](distrust-a-pass.md): plant bugs in the checked system and see the difftest find
   them.
5. Keep the issue open for the proof, and write the route you'd take into it, so the check is a
   step toward the proof and not a substitute for it.

**Why it works:** most of a claim's value is in catching regressions, and a checker run on thousands
of generated inputs catches them now. Writing the spec also forces the claim to be stated exactly,
which is where surprises surface.

**Example:**
- `shape::well_formed` (#21) checked that every parse is one tree, long before the proof.
- `align::aligned` (#634, #823) checks that the leaves follow the tokens. Writing its spec showed
  the claim as first stated was false: `steal`'s pieces keep their own kind, and `glue_two` merges
  two tokens.

**When it doesn't work:** the claim can't be decided from the data at hand (it quantifies over all
inputs, or needs the history of the run). Then decide a stronger, local property that implies it, or
add a ghost record of the history to the state.
