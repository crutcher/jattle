# The brief for provers, third kit

**Prove that some functions of Julia's `Base` are right for every input,** from the code that Julia 1.14.0-rc1 itself lowers. Your functions and your folder came with this brief.

Read `BRIEF2.md` first: its table of files, its traps, its rules and its answer hold. This page says what is new, and what is new does most of the work.

| New | What it does |
|---|---|
| `src/NAMEPaths.antt` | **written and proved already:** every path of your function, from its start or from the head of a loop to the next head or the end, one lemma each, under the answers to its tests. The heads are there too, with a variable for each place that changes. Add `pub mod NAMEPaths` to `src/Lib.antt` |
| `paths/NAME.txt` | the same as a tree to read. `NOT FOLLOWED … fails` or `stuck` is a path where the machine can't go on: show that its tests can't all have these answers, or the function isn't proved |
| `paths.py` | writes both. Rerun it with `-o 'sle mul'` to open words on the way: closed ones like `sle 64 0 (sub 64 (mul 64 8 8) 1)` then compute |
| `src/Cuts.antt` | the rules for these paths: `after` (a path to a head, then on), `ends_after`, and `loops`: one rule for any number of heads, in each other or not. `Good i` says what must hold of the end, so the end needs no name |
| `LEMMAS.txt` | every lemma of the finished proofs in a line, all of them public now. **Search it before you prove a fact about words** |

So your proof is: `value_of` and `throw_of` (in `Logic.antt`) around the paths; for each input, which path it takes; for a loop, one `Round`; and facts about numbers. Don't write states by hand.

The claims are in `src/Statements2.antt`. **You may not change them.** For each function write `src/NAME.antt` with `name_right : NAME_right`. Do the functions in the order given, finish one before the next, and note the time and the counts in `LOG.md` for each one apart. Machine lines are those that speak of states and paths; arithmetic is the rest. You have 45 minutes for all.
