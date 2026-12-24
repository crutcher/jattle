# RFC 11: hand-over

2026-12-23, about 22:45 UTC. The research phase without builds is done. [The
RFC](../../rfcs/11-proofs-about-programs.md) has the argument, and [README.md](README.md) lists the evidence.
This page is what someone needs to check it and go on.

## State

- **Branch:** `rfc/11`, cut from `rfc/base`. Its text is complete at `ce0500c`; later commits add this page and
  say what has been posted. Not pushed.
- **Verdict:** revise. Code read at `1bde1a2`. Up to `9af4afb`, `main` has changed no `.antt` file since.
- **What changed:** only files under `docs/frontier/`: the RFC and `reviews/11/`. Nothing under `crates/`,
  `docs/SPEC.md` or `tools/`.
- **Merging:** a trial merge is clean with `main` at `9af4afb` and with `rfc/base`.

| Checked | How | Result |
|---|---|---|
| [Logic.antt](Logic.antt) | `antt check --no-cache`, AnTT from the pinned toolchain | 31 declarations admitted, no holes. Eight planted errors refused |
| The oracle for `<:` | `against-verne.jl`, seeds 1 and 2, on rc1 and on the build with twelve fixes | The table below |
| The Julia bugs | The patches' 19 reproducers and the examples of #951 and #961 | All 21 show the bug on 1.14.0-rc1 |
| The two loop bugs | Run on Julia 1.10.11, 1.12.6, 1.13.5, rc1 and the 2026-12-23 nightly, and on a `verne` built at `f7dff84` | As in [loop-conditions.md](loop-conditions.md) |
| The binary's fuel | The demonstrator's loop on the same `verne` | Prints at `n = 50,000`, out of fuel at `n = 90,000` |
| The text | A review of the RFC and the logic, and a check of the related work's quotes and numbers, both before the commit | Their corrections are in |
| `presubmit.sh --static` | `RATTLE` set | Passed. Five generators' checks were skipped, since rc1 wasn't on `PATH` as `julia`. The RFC's last small edit was made while it ran |

## Final checks

None of these is needed for the text to stand. They are for before a push.

1. **The full presubmit,** with 1.14.0-rc1 first on `PATH` as `julia`, `RATTLE` set to the Rattle checkout, and
   `TMPDIR` on a disk with room: `tools/shell/presubmit.sh`. *Expected:* it passes. The branch is still on
   `rfc/base`'s `main` (`4b500b9`) and changes documents only.
2. **The toy proof** (seconds). In a new folder, put `Logic.antt` in `src/`, `pub mod Logic` in `src/Lib.antt`,
   and an `antt-project.json` with `{"name": "logic", "mounts": {"std": "RATTLE/antt/lib", "native":
   "RATTLE/antt/lib/native"}, "native-extensions": ["nat"]}`. Then `antt check --no-cache src/Logic.antt`.
   *Expected:* 31 admitted, 0 rejected, 0 with holes.
3. **The oracle** (optional). Build `//crates/verne/types/driver:types_driver_unproved`, then, under the Julia
   to test, `julia against-verne.jl DRIVER SEED 20000 [kinds]`. *Expected:*

   | Julia | Mode | Seed 1: wrong `true`, wrong `false` | Seed 2 |
   |---|---|---|---|
   | 1.14.0-rc1 | tuples | 73, 246 | 72, 241 |
   | 1.14.0-rc1 | `kinds` | 0, 952 | 0, 934 |
   | rc1 with twelve fixes | tuples | 0, 0 | 0, 2 |
   | rc1 with twelve fixes | `kinds` | 0, 72 | 0, 74 |

   The fixes for #540, #579 and #598 are being reworked, so the last two rows will change with the build.

## Not verified

- **The logic on the real `reval`.** Its rules are proved only for the toy, which has no `for`, calls, `catch`,
  heap or context.
- **The demonstrator and the frame lemmas on current `main`.** By reading, they still fit. Neither was built.
- **The Haskell.** Not compiled.
- **Every forecast.** By reading only.
- **Row 55 of the claims table,** the slowdown that the oracle found, is from the patches' notes.
- **"None found"** about a language or a paper rests on searches ([related-work.md](related-work.md), "What
  wasn't checked").

## Left

| Item | What | Forecast | Waits for |
|---|---|---|---|
| 1 | Recheck the demonstrator on `main` | under 30 lines, one build of `lower.dev` | builds |
| 2 | The frame lemmas in `dispatch/lemmas/` | 176 proved lines moved, 1–2 builds | builds |
| 3–6 | `SameBelow` proved, not assumed | 850–1,450 lines | item 2 |
| 7 | A decision procedure for `Supp` (optional) | 100–250 lines | a second program that needs it |
| 8 | A Julia user reads the `while` page | no work of ours | a reader; dropped if item 10 is chosen |
| 9 | The logic's first two rules on `reval` | 250–400 lines, 3–6 builds | item 1, and #962's fix if it is close |
| 10 | The page on `<:` | 150–250 lines of prose, no builds | the third decision below, and a reader |
| 11 | Fuel monotonicity for `eval_ir` (#346) | 80–200 lines | builds; over RFC 02's `s_run` if that has landed |

**Where to pick up:** items 1 and 2, which are independent. Then item 9, which is the test of the whole logic:
if the demonstrator's own proof doesn't get shorter with the rules, stop there.

## Decisions

For the two researchers, with what the RFC suggests:

1. Is a claim over `reval` "about the program"? **No:** the statement must name `run_program` or `run_stmts`,
   and the binary's fuel. This goes with ADR 0008 on `rfc/04`.
2. Who is the user? **A Julia compiler developer first.** A judgement, since only Verne's own work has used the
   specs so far.
3. Is publication a goal? **One page on `<:`, for Julia 1.14, then decide.**

Posted on #962, 2026-12-23: `break` in a loop's condition or iterator leaves the wrong loop in Verne. Waiting
for a yes to post:

- an `upstream-julia` issue: `continue` there is a syntax error in Julia 1.14;
- the refreshed text of #949, from the hub's `meta.py --issue 11`;
- the name of facts' monad, `ExceptT E (State S)`, in four files ([haskell.md](haskell.md)). A documentation fix
  for any PR that touches them.
