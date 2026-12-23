# RFC 11 review: experiment files

Files for [RFC 11](../../rfcs/11-proofs-about-programs.md), 2026-12-23. The proofs about dispatch and the demonstrator are from the review,
against `7f00e9a`. The pages below them are from the research phase of that evening, which ran no builds, against `1bde1a2`. Nothing here is part of a crate.

| File | What it is |
|---|---|
| [HANDOVER.md](HANDOVER.md) | Start here to go on: what was checked and how, what wasn't, what is left, and what waits for a decision. |
| [Demo.antt](Demo.antt) | The demonstrator: the sum loop from source bytes to a theorem about `eval_ir`, for every `n < 2^59`. It checks as a module of `crates/verne/lower/proofs/` (it imports `lower-refines`, which other crates can't). |
| [check_demo.sh](check_demo.sh) | Checks `Demo.antt` with lower's theorem step as `lower.dev` runs it, reusing an output base that has `lower`'s dependencies built, so no Bazel build is needed. |
| [WorldFrame.antt](WorldFrame.antt) | The world-frame lemma over `dispatch/specs`: entries born after world `w` don't change dispatch at `w`. It checks as a module of `crates/verne/dispatch/proofs/`. |
| [StoreFrame.antt](StoreFrame.antt) | The second frame lemma, as far as it goes: `dispatch` is unchanged by a grown store and more declarations that answer `is_sub` and `more_specific` as before on old handles, and appending declarations leaves `nominal_le` alone. Also a module of dispatch's proofs. |
| [check_worldframe.sh](check_worldframe.sh) | Checks `WorldFrame.antt` and `StoreFrame.antt` with dispatch's theorem step, in the runfiles forest `check_demo.sh` made. |
| [while-break-continue.md](while-break-continue.md) | The rendered area: `while`, `break` and `continue`, through `reval` and `lower`, with where Verne Core and Julia 1.14 part. |
| [related-work.md](related-work.md) | What a published semantics has meant for other languages: six questions for each project, with sources, and what that means for Verne. |
| [julia-bugs.md](julia-bugs.md) | Evidence that the specs already work as a semantics: the oracle for `<:`, measured again, and what found each of the 23 Julia bugs. |
| [haskell.md](haskell.md) | `Step`'s monad and `teq` in Haskell, by hand, and what a translation of all the specs would need. |
| [program-logic.md](program-logic.md) | The program logic recommended, the others considered, and what it needs from RFCs 01, 02 and 04. |
| [Logic.antt](Logic.antt) | Its triple and its rules for `x; y` and `while`, proved for a toy interpreter of `reval`'s shape. It stands alone, and `antt check` accepts it without a build. |
| [loop-conditions.md](loop-conditions.md) | Two bugs found on the way, one in Verne (on #962) and one in Julia 1.14 (not filed). |

## What Demo.antt shows (measured)

Every number below is from runs of `check_demo.sh` (or the same command by hand) on 2026-12-23, on the
shared machine at nice 19, CPUs 16-31, six threads.

- **The front end computes in the kernel.** `parsed` proves by `refl` that lexing and parsing the 81
  source bytes give the 54-node green tree. It needs one `unfolding` line naming 15 helpers that the
  lexer's and parser's specs mark `unfoldable` (the kernel says which, in its refusal).
  `antt nf` in the standalone front-end project (`tools/shell/spec_check.sh`) lexes it into 43
  tokens and parses it in 0.1 s.
- **So do `to_expr`, `desugar`, `resolve` and `lower`**: `r-is` gives the resolved tree by `refl`, and
  `count-is`, `labels-are` and `slots-are` give the lowered code's 21 items, 2 labels and 2 slots.
  `lower-refines`' three size premises follow by `grind`.
- **`reval` and `eval_ir` compute on it**: for `n = 10` both give 55 by `refl`, and `from-bytes` does
  the whole chain from the source bytes to `eval_ir`'s result in one `refl`. These need `unfolding`
  of `native.List.replicate`, `Builtins.call` and `Builtins.printed`.
- **The invariant closes.** `loop` proves, by induction on the iterations left, that `while_r` ends
  with `i = w` and `s = (1 + ... + w) mod 2^64`; `demo-reval` unrolls the statement to its loop by
  computation and applies it; `demo` transports `lower-refines` along it; `demo-closed` states it as
  the RFC does, `w(w+1)/2 mod 2^64`, for all `w < 2^59`, with any fuel past some `k`.
- **Size:** 192 non-blank, non-comment lines (285 in all, before the loop probes below were added): 38 of header and the parse, 68 from the
  parse to `lower` (the written-out tree, the size facts, the `n = 10` and from-bytes checks), 62 for
  the loop, 24 for `Supp` and the transfer. The proof proper (loop plus transfer) is 86 lines.
- **Time:** the whole module adds about 1 s of wall time (1.5 to 2 s of CPU) to a 1.8 s run that loads
  lower's cached proofs; peak resident memory about 1 GB, most of it the crate's.
- **Plants refused:** the RFC's own (`s += i` before `i += 1`, in the source: `from-bytes` then
  computes 45, not 55, and 13 claims fail); a final value off by one; `w*w/2` for `w(w+1)/2`; the bound
  raised to `2^61`, past `while_r`'s fuel; the body's two statements swapped in the written-out tree;
  `reval` of `n = 10` claimed to be 56.

- **Loop probes** (the file's last section, 33 more lines, 26 s from cold): `while true; break _ 42; end`
  and `while true; break blk 42; end` parse with no diagnostic, and `reval` and `eval_ir` give `nothing`
  for them, where Julia 1.14 gives 42 and a syntax error; a body-local read on the second iteration throws
  `UndefVarError: t`, as Julia does. Julia's answers, planted, were refused.
- **Quick fix 15's reproducers** (`qf15-a` to `qf15-c`, 13 more lines, 32 s from cold): the three
  programs run whole by `run_program`, the CLI's semantics, print `nothing`, `nothing` and `3`, ending
  normally; Julia 1.14.0-rc1 prints `42` and gives two syntax errors. Julia's output, planted, was refused
  for the first and third.

## What WorldFrame.antt shows (measured)

- **The lemma holds and is cheap.** `world-frame`: if every entry of `extra` is born after `w`
  (`w < Entry.min e`), then `dispatch store ds (table ++ extra) w ct ≡ dispatch store ds table w ct`. Nine
  helper lemmas carry it through `applicables`, `beats`, `wins`, `first_winner` and `decide`.
- **Size and time:** 72 non-blank, non-comment lines (101 in all); `check_worldframe.sh` takes 1.8 to
  2.8 s, with dispatch's own proofs from the seeded cache.
- **Plants refused:** an entry born at `w` itself allowed (`w ≤ Entry.min e`); the new entries put first
  (`extra ++ table`).
- **What it does not cover:** `define_defs` only appends entries, which is what the lemma needs; but
  defining also grows the store and the declarations (`sig_of` interns each signature's nodes in the store,
  `declare_defs` adds a function's declaration), and `dispatch` reads both. A contract that survives later definitions needs a second frame
  lemma, over `types`' subtyping, that a larger store and more declarations leave the old ones' answers
  alone: StoreFrame.antt, below.

## What StoreFrame.antt shows (measured), and what it leaves (forecast)

- **Proved:** `store-frame`. If `is_sub` and `more_specific` give the same answers in the grown store and
  declarations on every pair of handles below `n` (`SameBelow`), then a call of a type below `n`, against a
  table whose signatures are below `n`, dispatches as before. `dispatch` reads the store and the
  declarations through nothing else. `define-frame` combines it with `world-frame`: entries born after
  `w`, a grown store and more declarations together leave dispatch at `w` alone.
- **Proved:** `nominal-append`. Appending declarations leaves `nominal_le` alone on old declarations,
  given `DeclsOk` (a declaration's supertype comes before it), which keeps each chain among the first ones.
- **Size and time:** 104 non-blank, non-comment lines (143 in all). With `WorldFrame.antt` cached, the
  check takes 0.9 s. It passed on its first full run, so three plants were run: a false `nominal-append`
  (`b a` for `a b`); `SameBelow` without its `more_specific` half (`beats-same` fails); `a ≤ length ds`
  for `a < length ds` in `reaches-append`. All three were refused.
- **Left (forecast): `SameBelow` itself**, the `types` half, for old handles of a well-formed, declared
  store. Three parts:
  - *`is_sub`, more declarations, same store:* no blocker found. `atoms` doesn't read the declarations,
    and `cover` reads them only through `nominal_le` on declaration indices from old nodes. It needs an
    "atoms name only old declarations" lemma (mirroring `types/lemmas/Fuel.antt`'s `BelowBy`, with
    `Atoms.antt:1077`'s kinds fact) and a `covers_node` congruence over `nominal-append`. About 200–250
    lines.
  - *`is_sub`, a bigger store:* stuck. The store's length sets the step budgets (`length store`,
    `deep store`) and the `Vararg` split bound (`bound store`, `specs/Atoms.antt:311`), so the old types'
    atoms change. The way round is `is_sub-sound` and `is_sub-complete` (`lemmas/Equal.antt:158-166`) with
    `mem-ext` (`lemmas/Stable.antt:252`). But `subtype` takes `teq store ds` as type equality, and the
    existing extension lemmas fix that equality. In the bigger store, a new handle equal to an old `u`
    puts its type object in `Type{u}`, so membership changes. What is missing is `teq-ext`, by strong
    induction on handles with `teq`'s transitivity (`trans-below`). About 300–500 lines.
  - *`more_specific`:* `term`, `od` and `ms` (`specs/Specific.antt:36`, `:320`, `:358`) run on
    `fuel store = 4 * deep store` and call `is_sub`. Fuel stability, lookups below the prefix, and the
    two parts above. About 300–600 lines.

  In all about 850–1,450 lines. It belongs in `types/lemmas/`, beside `Prefix`, `member-ext` and the
  soundness and completeness theorems it would use.

## What it cost to get there

Two things the RFC did not foresee, both cheap once known:

- `grind` on `1 ≤ 18446744073709551615` (a `k < lw.top` component of `Supp`) overflows the checker's
  1 GiB stack: it compares by counting. Named lemmas `t0`, `t1` (`0 < lw.top`, `1 < lw.top`, which
  `grind` proves when the bound is not yet unfolded) avoid it. So does giving `grind` the slot count as
  a fact (`two-slots`), where it would otherwise compute `names` through `resolve`.
- `Supp` has to be written out as a nested tuple that mirrors the tree. For this program it is five
  lines; for a larger one it wants a decision procedure (`Supp` is decidable on a concrete tree).
