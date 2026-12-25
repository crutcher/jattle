# The brief for provers, second kit

**Prove that one function of Julia's `Base` is right for every input,** from the code that Julia 1.14.0-rc1 itself lowers. Your function's name and your folder came with this brief.

Your folder is a copy of the project: work only there. `./run.sh check --allow-holes src/NAME.antt` checks a file, `./run.sh type src/NAME.antt x` gives a type. Load the skill `antt` before you write any AnTT; it is close to Agda and differs in many small ways.

| File | What it holds |
|---|---|
| `src/Statements.antt` | the claim: `NAME_right` is a type. **You may not change it** |
| `look.sh` | **start here:** runs your call at variables up to the first undecided test, and prints the step, the statement and its values. Read its head for the options |
| `src/ExampleLoop.antt` | **a worked loop, 75 lines: read it whole** |
| `src/Logic.antt` | the rules: `go`, `via`, `call_` and `call_throws` (use a theorem about a call), `trimmed` and `loop`, `value_of` and `throw_of` (from a run by itself to `Returns` and `Throws`) |
| `src/Fast.antt` | `fast k s`: k steps. It is the machine of `Kernel.antt`, but `ifelse` on two words doesn't stop it |
| `src/Gcd.antt`, `Mod.antt`, `Invmod.antt`, `Ispow2.antt`, `Ndigits.antt`, `Fld.antt`, `Lcm.antt` | finished proofs, with number lemmas about words to import (`grep -n '^pub\|^abbrev pub'`): signs, `mag`, `ashr`, `low_zeros`, `gcd`; `as_int` in `Mod.antt`; a signed word as a sign and a size, with its products and quotients, in `Lcm.antt` (`Rep`); `each` and `pick` in `Ndigits.antt` (a fact at every number below n, by trying them all) |
| `src/Words.antt`, `src/Kernel.antt`, `src/Image.antt` | what primitives compute; the machine; the lowered bodies (`body_N`). Search the last one, don't read it whole |
| `export/trace.jl` | `julia -O1 --startup-file=no export/trace.jl 'gcd(12, 18)'`: each statement of a real run with its step number (`-d2` one call deeper). Julia is `$HOME/.local/opt/julia-1.14.0-rc1/bin/julia`, `Base` is in `share/julia/base` there |

Write `src/NAME.antt` with `name_right : NAME_right` in it (say `pub mod NAME` in `src/Lib.antt`). It counts when `./run.sh check src/NAME.antt` ends with exit 0: no hole, no axiom, no error.

**How such a proof goes.** `look.sh` shows the first test. Give its answer on the command line and look again, to the end: now you know every path and what it returns. Each path is then one line, `rw (answers) refl`, about `fast k (calling […] [])`, under `unfolding same_word band` (these two let closed tests inside `>>` and `<<` run; open other words only if a closed test waits for them). A loop needs its head with the live slots, one turn, and a measure. What is left are facts about numbers: keep them apart from the machine, as lemmas at variables.

**Traps that cost the others a run or more.** Facts about tests are written as they stand after unfolding: `eqb a 0 ≡ false`, not `same_word`; a test that runs twice is listed twice, `rw (a, b, a) refl`. If `rw` opens `mag` under your equation, put the `mag` equations first. A `where` block can't call the function that it stands under. `omega linear` with a product of two `of_nat` needs `unfolding computes` (from `native.Int`). `absurd (omega linear)` settles clashing signs in ℤ. Never ask `nf` for a raw state: it opens everything; `look.sh` doesn't. `rw` rewrites every occurrence, witnesses too.

**Rules.** Never weaken the claim; if you think that it is false, find the input, run it in Julia, and say so: that is the best result of all. Post nothing, commit nothing. Prefix long commands with `timeout 100`. You have about an hour: stop then, and hand over what you have, with the open goals written down.

**Keep a log** in `LOG.md` in your folder as you go: the time at each start and end (`date -u`), how many times you ran the checker and `look.sh` (count them), what blocked you and for how long.

**Answer in at most 15 lines:** proved or not; the lines of your file, split into the machine's part and the arithmetic; minutes; checker runs; the two things that cost most; what in the kit helped, what didn't, and what is missing.
