# Case 0007: a file whose first byte is `)` or `]` fails with an `AssertionError`, not a `ParseError`

- **Issue:** #537 (`upstream-julia`); no upstream issue found (JuliaLang/julia searched for "linenode
  provenance", 2026-12-25)
- **Julia:** 1.14.0-rc1, `JuliaLowering/src/eval.jl` (`SourceByteTable`'s check on each span); new in 1.14
- **Applies to:** the CLI's syntax error report, `crates/verne/cli/specs/Lib.antt` (`syntax_report`,
  `stderr_report`), which Verne gives for every syntax error alike
- **Decided by:** the maintainer, 2026-12-25, on #537 ("record both", answering the `decision` comment;
  [the answer](https://github.com/crutcher/verne/issues/537#issuecomment-8075235912)). Verne already gave
  the `ParseError`, so the decision records it and changes no behaviour.

## The bug

A file whose first byte is a closing bracket stops at an internal assertion where Julia reports a
`ParseError` for the same bracket anywhere else. On 1.14.0-rc1 (rerun 2026-12-25, through
`tools/shell/julia_probe.sh`):

```
$ printf ')' > t.jl && julia t.jl
ERROR: LoadError: AssertionError: linenode provenance; expected SourceCode
in expression starting at /…/t.jl:1
```

The same, with exit status 1, for `]`, for `)` and a newline, for `)f(a,`, and through
`include_string(Module(), ")", "FILE")`. A `ParseError` is reported, as it should be, for `1\n)`,
` \n)` and `#c\n)` (`` unexpected `)` `` at 2:1), and for `= 1`, whose error is also at the first byte.
Julia 1.13.5 reports the `ParseError` for a leading `)` too:

```
ERROR: LoadError: ParseError:
# Error @ /…/t.jl:1:1
)
╙ ── unexpected `)`
```

## Why it qualifies

1. **Shown:** the reproduction above, and the cause in the source. JuliaLowering gives each
   statement's provenance as a byte span; a `LineNumberNode`'s is `(line, -5)`
   (`LINENODE_SPAN_END`, `eval.jl:357`). `SourceByteTable` (`eval.jl:220-249`) tells the two apart by
   `@assert 0 < s[2] "linenode provenance; expected SourceCode"` (`:232`). The error node that parsing
   lifts out of a leading closer has an empty span at the first byte, `(1, 0)`, so its end is 0 and
   the check takes it for a `LineNumberNode`'s. An empty span anywhere later ends above 0, which is
   why only the first byte fails. The maintainer's fork carries the fix on `verne/1.14-patches`
   ("JuliaLowering: Accept an empty span at the first byte"), which tests `s[1]` instead.
2. **Recorded:** #537.
3. **Obvious fix:** Julia reports this `ParseError` for every comparable input (a closer after a
   line, a space or a comment, and an error at the first byte that isn't a closer), and 1.13.5 did
   for this one. An internal assertion is no report of the user's mistake.

## What Verne does

The report is the one Julia gives for a closer anywhere else: `ERROR: LoadError: ParseError:`, then
`# Error @ FILE:1:1`, the line, and `` ╙ ── unexpected `)` ``, the stack frame and `in expression
starting at`, with exit status 1 (checked on a build of main, 2026-12-25, for `)`, `]`, `)` and a
newline). Verne keeps no provenance table to assert on, so its report doesn't depend on where the
error is.

- The difftest's cli generator keeps away from these inputs: `gen_program_text` puts a newline before
  a program that would start with a closer.
- **Still open, under #963:** ADR 0001 asks the conformance tooling to set the affected inputs aside
  and say how many it set aside. The difftest rewrites them without counting, and no conformance
  program yet holds Verne's report for a leading `)` (the `syntax_errors` expectations are Julia's own
  output, which here is the crash). #963 keeps that half, with the citations in the CLI's README and
  `tests/conformance/syntax_errors/README.md`.
