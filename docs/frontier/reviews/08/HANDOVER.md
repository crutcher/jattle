# RFC 08: hand-over

*2026-12-23, late evening.* The follow-up's items are done and pushed (#929). Since then the catch-up with the Julia
bug tracker (#245) is done, without builds. The argument is in [the RFC](../../rfcs/08-fidelity-charter.md), the
evidence in [README.md](README.md). This page is what is needed to check it, push it and go on.

## State

- **Branch:** `rfc/08`. `origin/rfc/08` and draft PR #929 are at `1d7bdfb`. The catch-up is `204993b` (evidence),
  `2c3dcd5` (the RFC), `3cc71a9` (#956 and #957 cited) and `f666ae1` (`x^-1`'s two counts). The commits after them
  add this page and name Julia by version, not by a home-folder path. Not pushed.
- **What the catch-up changed:** only files under `docs/frontier/`, and nothing in the proved spike `pow/`.
- **What it settled:**
  - 1.14.0-rc1 stays the reference until §1's three conditions hold.
  - #917's fix is the fusion map's last site fused.
  - The ledger has all 22 bugs that #245 tracked at 22:18 UTC.

| Checked | How | Result |
|---|---|---|
| The upstream bugs | Each reproducer but #926's, on 1.13.5, rc1, the nightly and 1.14.0-rc1.12 (`9ed7cc5011`, twelve fixes, #917 among them) | `out/catchup.txt`: every one shows on rc1 and the nightly |
| #917 on the fusion map | rc1.12's `x^n` on 10^6 inputs against `pow_model.py` | 0 mismatches with every site fused, 128,078 with the last one unfused |
| "Correctly rounded" by range | `probes/pow_ranges.jl`, 60,000 inputs a row | the RFC's table, Evidence |
| `x^-1` against `x^n` at -1 | `probes/pow_inv.jl` on six Julias | 247 of 10^6 differ. The patches work has 5,039 of 19,960,568, the same rate ([pow-inv.md](pow-inv.md)) |
| Conformance programs under `-O1` and under the patched build | All 462, by `drift.sh` | 0 differ under `-O1`, 6 under the patched build |
| Type hashes on 1.14.0-rc1.12 | `typehash_model.py`, two processes | 89 of 89 |
| The text | An independent review of the draft, before the last small edits (#961's row, #956, #957, #963 and `x^-1`'s second count) | Its findings are in |
| `presubmit.sh --static` at `f666ae1` | rc1 first on `PATH`, `RATTLE` set | passed, exit 0 |

## Final checks

1. **The full presubmit,** in this branch's own worktree, with a clean tree. The user asked to be checked in with first:

   ```bash
   DIFFTEST_PATIENCE=1200 RATTLE=<the Rattle checkout> TMPDIR=<a folder under /var/tmp> \
     PATH=<the folder whose julia is 1.14.0-rc1>:$PATH \
     nice -n 19 taskset -c 16-31 tools/shell/presubmit.sh
   ```

   - **Expected:** the last line is `Presubmit passed for <head>.`, `build/presubmit.ok` holds that hash, and
     `git status` stays clean. No Rattle or AnTT file changed since `1d7bdfb`, so on a warm cache nothing should be
     proved again.
   - `DIFFTEST_PATIENCE` is how long a comparison waits for Julia. RFC 04's run failed at the default 300 s, under
     load.
2. **Then the push** (the hub's log has the user's yes, 2026-12-23): `git push origin rfc/08`, and #929's new body (drafted, with the
   coordinating session). Fill in the presubmit's commit there first.
3. **Refresh #923 and #920** from the cards on `rfc/meta` (`meta.py --issue 08`, `meta.py --issue`).
4. **When `main` is merged,** here or through the prepared `rfc/base` (`a72029f`): a trial merge is clean.
5. **Before the push, look at #245 again.** The bugs' states change daily, and the ledger's table is dated.

## Not verified

- **#926** has no reproducer file, so its row is from its issue.
- **The fixes' states** (ready, being reworked, being tested) are #245's, not checked here.
- **The patches work's second count for `x^-1`** is theirs, not rerun here.
- **`-C x86-64` on the patched build:** it refuses to start ("Your CPU does not support the CX16 instruction"). The
  no-FMA figure for #917's fix is from rc1 with the fix loaded (`probes/pow917.jl`).

## Left

| What | Forecast | Waits for |
|---|---|---|
| ADR 0001 cases for #537 and #189 | in #963 | #963, not this branch |
| Swap the spike's last site with its planted bug `site-F-fused`, and rerun the plants and the 10^6 inputs | one or two build cycles | the reference changing |
| RFC 11's ask: version data for published pages, and a fidelity gate (each form the parser accepts is modelled, refused or listed as a fault) | none made | whoever takes RFC 08 next |
| RFC 07's note (hub log, 07 → 08), not read into the RFC yet: every `show` of an old type prints world numbers, so #773's Relation row covers `println(p)` too, and it holds only if Verne's counter moves by Julia's amounts; `gensym` numbers in `macroexpand`'s output are Relation | an edit to the text | whoever takes RFC 08 next |

## Decisions

- **The maintainer:**
  - match `-O1`'s `sum`;
  - copy rc1's unfused last `muladd` in `x^n`, or declare a difference. #917's fix would settle it upstream;
  - ARM as a reference;
  - the patched 1.14 as the reference, once the three conditions hold. The RFC suggests a fourth: #915's fix lands
    with #926's.
- **The user:** when the bugs go upstream (#245), and the check-in before the final presubmits.

## Cleanup

- **The worktree:** `bazel clean --expunge` before removing it.
- **Scratch:** the folder `rfc08-scratch` in the user's cache folder, about 400 MB. Everything needed from it is
  committed.
- **Refs:** `review/rfc-08`, `refs/backup/review-rfc-08` and `refs/backup/rfc-08` (`1d7bdfb`). None has a file of
  this RFC that the branch lacks.

**Added by the coordinator (2026-12-24):** merged with `rfc/base` `e457179` (`main` at `8b1ec6a`), cleanly. Since #950
and #980, `pow` carries `#![total]` and `#![never_panics]` (its loop's measure is `n`, in `proofs/Invariants.antt`),
and its checks are `expect_that_io!`. `bazel test //docs/frontier/reviews/08/pow:pow08_test` passed, proved.
The scripts take Julia from `JULIA_RC1`, `JULIA_NIGHTLY` and `JULIA_1_12`, as the README says.
