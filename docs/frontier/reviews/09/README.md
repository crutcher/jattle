# Experiments for the review of RFC 09

> **On `main`, without two spikes** (2026-12-25, #1891's answer 2). The category-table spike (`table/`)
> and the `isprint` migration's dump driver (`migration/`) are left out. Their result is in `main`'s
> `crates/util/unicode` (#1437), and their code stays on #1502's branch,
> `crutcher/a469d9/rfc09-after-unicode`. The RFC and the hand-over still cite them by those paths.
> The decision is [ADR 0009](../../../../adr/0009-foreign-surface/README.md).

Run on 2026-12-23 against Julia 1.14.0-rc1 (the juliaup channel `1.14.0-rc1`, commit `31c5bbd0476`),
with Julia's source read at tag `v1.14.0-rc1` and Verne at `7f00e9a`. Every Julia command ran as
`nice -n 19 taskset -c 16-31 julia +1.14.0-rc1 --startup-file=no`. No Bazel build was run: the machine
had four Bazel servers and a load average over 60, so the category-table spike is scoped in the RFC,
not run. Large intermediate files (the difftest's cases and oracle answers, the `Char` check's
strings) were deleted; the scripts regenerate them.

| Folder | What | Result |
|---|---|---|
| `probes/` | Claims 1–4 of the brief: `char.jl`, `alignment.jl`, `hash.jl` (run in three processes), `typehash.jl` and `structhash.jl` (run under three Julia builds), `pcre.jl`; and the research's `sz.jl` table counts | outputs in `*.out` |
| `char/` | The cheap `Char` check: `check.py` ports `crates/util/utf8/src/lib.rt`'s `decode` and compares its boundaries, validity and a Julia-layout `u32` with rc1 (`chars.jl`) | `check.out`: 34,893 strings, 0 differ; `utf8::Decoded` stands for more than one character in 144 cases |
| `ledger/` | #103's scan rerun on 1.14: `scan.jl` (parsed `base/`), `lowered.jl` (lowered code of every Base method in the system image), `sample.tsv` (60 symbols classified by hand) | `scan.out`, `lowered.out`, `symbols-1.14.0-rc1.tsv`, `lowered-only.tsv` |
| `regex/` | The coverage spike: `extract.jl` (every regex literal in `base/` and the in-tree stdlibs), `proto.py` (a backtracking matcher for the subset), `oracle.jl` (rc1's `Regex`), `difftest.py` (coverage, then the difftest), `rules.jl` (two PCRE2 rules the difftest found) | `patterns.tsv`, `dynamic.tsv`, `report.seed{9..13}.txt`, `rules.out` |

To rerun, from this folder (`J` is the Julia command above):

```bash
$J probes/hash.jl                                     # three times, then diff the outputs
python3 char/check.py "$J" 20000
$J ledger/scan.jl <dir with base/> ledger/symbols-1.14.0-rc1.tsv
$J ledger/lowered.jl ledger/symbols-1.14.0-rc1.tsv ledger/lowered-only.tsv
$J regex/extract.jl <dir with base/ and stdlib/> regex/patterns.tsv
python3 regex/difftest.py "$J" 9                      # writes regex/report.txt
```

`<dir with base/>` is an export of the tag:
`git -C JULIA archive v1.14.0-rc1 base stdlib | tar -x -C DIR`, JULIA being a Julia checkout.

## The regex prototype

`proto.py` is 592 lines: a parser of about 340 lines (the subset's syntax, Julia's compile options, and
the errors PCRE2 gives inside it) and a matcher of about 130. It reproduces no PCRE2 error message or
offset; it only says that a pattern is refused. The difftest found four PCRE2 rules that the first
version got wrong, all now in `proto.py`:

1. A bounded repeat is copies of its item: `X{0,2}` is `(?:X(?:X)?)?`. Only an unbounded loop (`*`,
   `+`, `{n,}`) stops after an iteration that matched nothing. So on `"a1"`, `((?!x)|a){0,2}1` captures
   `"a"` and `((?!x)|a)*1` captures `""` (`rules.out`).
2. Under `x`, white space may sit between a quantifier and its `?` or `+`: `a+ ?` is lazy.
3. `^`, `$`, `\b`, `\B`, `\A`, `\z` and `\Z` can't be quantified (a compile error).
4. A counted quantifier with nothing before it is an error, not a literal `{`.

Julia's `RegexMatch` wrapper adds one more rule, now in `difftest.py`. It turns PCRE2's byte offsets
into `SubString(str, start + 1, prevind(str, stop + 1))` (`base/regex.jl:441-449`). Under the `a` flag a
match can start or stop inside a character: a stop inside one widens the match to the character's
end, and a start inside one throws `StringIndexError`.
