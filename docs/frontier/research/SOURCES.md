# Sources and left-out outputs

The nine research agents worked in a session scratchpad under `/tmp`. Everything worth keeping from it is
on this branch: the reports (`*.md`), the probe scripts and the small outputs (`probes/`). This file says
what was left out and how to get it back.

A full copy of the scratchpad, without the five large libm sweep files, is also kept outside the repo, at
`~/.local/share/verne-frontier/scratchpad-a500f06a/` on the research machine. It holds the downloaded
papers listed below. It is a convenience, not the record: everything below can be fetched or regenerated.

## Outputs left out, and how to regenerate them

| Left out | Size | Regenerate with |
|---|---|---|
| `fidelity/libm_rc1.txt`, `libm_n.txt` | 2 × 164 MB | `julia +1.14.0-rc1 probes/fidelity/libm.jl > libm_rc1.txt` (seeded `Xoshiro(7)`, so the inputs repeat). The nightly run used 1.15.0-DEV.1397 (commit 14085d32, 2026-12-22), which juliaup can't reinstall, so its differences from rc1 are kept: `probes/fidelity/out/libm_rc1_vs_nightly.txt.gz`, 19,923 lines of `function input rc1-bits nightly-bits` (6,370 `sin`, 6,372 `cos`, 7,181 `tan`; no other function differs). |
| `fidelity/s_def.txt`, `s_interp.txt`, `s_nofma.txt` | 3 × 16 MB | `probes/fidelity/libm_s.jl` under the three command lines in `probes/fidelity/out/p4.out` (default, `--compile=min`, `-C x86-64 --sysimage-native-code=no`). Default and `--compile=min` agreed exactly. Without FMA, 2,793 of 360,000 results differed: `sinh` 2,228, `cosh` 251, `asin` 217, `tanh` 83, `exp` 6, `tan` 3, `expm1` 2, `atan`, `cos`, `sin` 1 each. |
| `fidelity/out/{rc1,v112,nightly}/` | 954 files | `probes/fidelity/drift.sh <label> <julia command>` from the research folder. The summaries are kept: `rc1.diff` and `nightly.diff` are empty (every conformance program matched), and `v112.diff` lists the 22 programs where Julia 1.12.6 differs. |
| `base/d{2000,4000,8000,16000}.jl`, `m800.jl`, `n{1000,4000,8000}.jl` | 1.8 MB | `python3 probes/base/gen.py <outdir>`. Checked byte-for-byte against the originals. |
| `perf/defs_{1600,6400}.jl`, `globs_6400.jl` | 180 KB | `python3 probes/perf/gen.py` (run in an empty folder). Checked byte-for-byte. |
| `perf/*.data`, `perf/*.err` | — | Empty or a `perf_event_paranoid` refusal: `perf` wasn't usable, so `samp.sh` sampled with `gdb` instead. Its samples are kept in `probes/perf/out/`. |
| `control/344.md` | 61 KB | Issue #344 with its comments: `gh issue view 344 --comments`. |

`probes/recheck.jl` is the script that rechecked the key 1.14.0-rc1 claims before the RFCs were written.

## Papers the agents downloaded

Kept outside the repo (copyright), by local file name. Each report cites what it read, with links.

| Stream | File | Paper | Where |
|---|---|---|---|
| base | `m.txt` | Flatt, *Composable and Compilable Macros: You Want It When?* (ICFP 2002) | https://users.cs.utah.edu/plt/publications/macromod.pdf |
| control | `ocaml.pdf` | Sivaramakrishnan et al., *Retrofitting Effect Handlers onto OCaml* (PLDI 2021) | https://arxiv.org/abs/2104.00250 |
| heap | `cakeml.pdf` | Sandberg Eriksson, Myreen, Åman Pohjala, *A Verified Generational Garbage Collector for CakeML* (JAR 2019) | https://doi.org/10.1007/s10817-018-9487-z |
| heap | `gc26.pdf` | Wang, Stark, Appel, *Verification of a Generational Garbage Collector* (CertiGC) | https://arxiv.org/abs/2609.13186 |
| heap | `myreen.pdf` | Myreen, *Reusable Verification of a Copying Collector* (VSTTE 2010) | https://www.cl.cam.ac.uk/~mom22/myreen-vstte10.pdf |
| heap | `gammie.pdf` | (download failed: an HTML page) | — |
| programs | `jules.pdf` | Pelenitsyn et al., *Type Stability in Julia* (OOPSLA 2021) | https://arxiv.org/abs/2109.01950 |
| programs | `juliette.pdf` | Belyakova et al., *World Age in Julia* (OOPSLA 2020) | https://arxiv.org/abs/2010.07516 |
| programs, types | `thesis.pdf`, `tsys.pdf` | Chung, *A Type System for Julia* (PhD thesis, 2023) | https://arxiv.org/abs/2310.16866 |
| proofeng | `1910.09336.pdf`, `x.pdf` | The mathlib Community, *The Lean Mathematical Library* (CPP 2020) | https://arxiv.org/abs/1910.09336 |
| proofeng | `2010.00774.pdf` | Ringer et al., *Proof Repair across Type Equivalences* (PLDI 2021) | https://arxiv.org/abs/2010.00774 |
| proofeng | `esop16.pdf` | Owens, Myreen, Kumar, Tan, *Functional Big-step Semantics* (ESOP 2016) | https://www.cl.cam.ac.uk/~mom22/esop16.pdf |
| proofeng | `popl15-gu.pdf` | Gu et al., *Deep Specifications and Certified Abstraction Layers* (POPL 2015) | https://doi.org/10.1145/2676726.2676975 |
| proofeng | `qed.pdf` | Ringer et al., *QED at Large* (FnTPL 2019) | https://arxiv.org/abs/2003.06458 |
| proofeng | `raft.pdf` | Woos et al., *Planning for Change in a Formal Verification of the Raft Consensus Protocol* (CPP 2016) | https://homes.cs.washington.edu/~mernst/pubs/raft-proof-cpp2016.pdf |
| proofeng | `sel4.pdf` | Klein et al., *Comprehensive Formal Verification of an OS Microkernel* (TOCS 2014) | https://doi.org/10.1145/2560537 |
| proofeng | `sel4b.pdf`, `verdi-pbd-woos-cpp16.pdf` | (downloads failed: HTML pages) | — |
| types | `oopsla.pdf` | Zappa Nardelli et al., *Julia Subtyping: A Rational Reconstruction* (OOPSLA 2018) | https://doi.org/10.1145/3276483 |
| types | `pldi.pdf` | Belyakova, Chung, Tate, Vitek, *Decidable Subtyping of Existential Types for Julia* (PLDI 2024) | https://doi.org/10.1145/3656421 |
| types | `chung.pdf` | (download failed: a text error page) | — |
