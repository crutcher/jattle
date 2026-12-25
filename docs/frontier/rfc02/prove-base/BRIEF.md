# The one brief for every prover

**Prove that one function of Julia's `Base` is right for every input,** from the code that Julia 1.14.0-rc1 itself lowers. Your function's name and your folder came with this brief.

Your folder is a copy of the project: work only there. `./run.sh check --allow-holes src/NAME.antt` checks a file, `./run.sh nf` and `./run.sh type` evaluate and ask. Load the skill `antt` before you write any AnTT; it is close to Agda and differs in many small ways.

| File | What it holds |
|---|---|
| `src/Statements.antt` | the claim: `NAME_right` is a type. **You may not change it** |
| `src/Run.antt` | `calling`, `Returns`, `Throws`, `at`, `at-add`, `and_then` |
| `src/Kernel.antt` | the machine: `step`, `do_prim`, frames |
| `src/Words.antt` | what the primitives compute; each is shut until you name it on an `unfolding` line |
| `src/Image.antt` | the lowered bodies (`body_N`, with the method's name above) and the tables. Search it, don't read it whole |
| `src/Example.antt` | a finished proof of a loop, on an older and smaller kernel: read it for the method, it doesn't check here |
| `Base` itself | `$HOME/.local/opt/julia-1.14.0-rc1/share/julia/base` |

Write `src/NAME.antt` with `name_right : NAME_right` in it (say `pub mod NAME` in `src/Lib.antt`). It counts when `./run.sh check src/NAME.antt` ends with exit 0: no hole, no axiom, no error.

**How such a proof goes.** The machine runs inside the checker, at variables too. So `at 25 (calling […] fs) ≡ …` holds by `refl` as long as no branch depends on a variable. Where one does, say what the test's answer is, rewrite, and run on. For a loop, write down the state at its head and prove one turn. Then the arithmetic is left: a lemma about numbers, kept apart from the machine. Keep `Words` shut while you run.

**Rules.** Never weaken the claim; if you think that it is false, find the input, run it in Julia, and say so: that is the best result of all. Post nothing, commit nothing. Prefix long commands with `timeout 100`. You have about an hour: stop then, and hand over what you have, with the open goals written down.

**Keep a log** in `LOG.md` in your folder as you go: the time at each start and end (`date -u`), how many times you ran the checker (count them), what blocked you and for how long, and anything that you wrote and that the next prover would need too.

**Answer in at most 15 lines:** proved or not; the lines of your file, split into the machine's part and the arithmetic; minutes; checker runs; the two things that cost most; what would have halved your time.
