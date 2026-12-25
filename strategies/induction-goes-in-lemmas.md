# Induction goes in lemmas

**Signal:** the goal needs a fact about a recursive spec function for all inputs, such as how it
distributes over `++`, or what one more step of a loop's list does. No combination of the printed
facts gives it.

**Move:**
1. State the fact as a `pub` lemma about the spec alone, with no Rattle names:
   `below-append : (limit : ℕ) (xs ys : List ℕ) → below limit (xs ++ ys) ≡ below limit xs ++ below limit ys`.
2. Prove it by cases and a recursive call, each case closed by `grind` with the recursive call as a
   fact.
3. Give it to the goal's `grind`, or add it to `default_tactic` when many goals need it.
4. Before proving, search for it (`bun tools/typescript/src/lemmas.ts WORDS`, `crates/rattle/facts`).
   If it is general, put it in a `lemmas/` file other crates can import.

**Why it works:** tactics do no induction. A lemma proved once by recursion is, to `grind`, just
another equation.

**Example:** #21's tree lemmas (`crates/verne/syntax/lemmas/Tree.antt`): reading trees in two parts
(`trees-app`), and on a deeper stack left alone (`trees-base`), let every parser function's `keeps`
goal close by the tactic. #811/#816 moved one byte-string equality (`same_bytes`, its laws) into
`crates/rattle/facts/lemmas/` (`Bytes.antt`, `BytesLaws.antt`), where lexer, base and eval share it.

**When it doesn't work:** the lemma's recursion doesn't match the spec's. Restate the spec function so
it recurs on the structure the proofs walk (a list from the front, the fuel one at a time), or prove a
generalized lemma (with an accumulator) and specialize it.
