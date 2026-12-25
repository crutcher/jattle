# Quick fix 11: with `2>&1`, `verne` prints all of stdout before all of stderr

*Issue draft, not filed. Checked 2026-12-23 with Julia 1.14.0-rc1 and the `verne` binary built from `main` that morning; the code rechecked at `4b500b9`. Source: RFC 02, foreign report. Labels: `bug`, `area:cli`, `conformance`.*

## Problem

```julia
println(1)
x = 1
for i in 1:2
 x = i
end
println(2)
```

| Run | Order |
|---|---|
| Julia, `2>&1 \| cat` (pipe) | `1`, the soft-scope warning, `2` |
| Julia, `> f 2>&1` (file) | the warning, `1`, `2` (stdout to a file is a buffered `IOStream`) |
| `verne`, either | `1`, `2`, the warning |

`verne` matches neither. `ran` collects the run's stdout and stderr and emits them at the end, stdout
first (`crates/verne/cli/src/session.rt:51-52`). Conformance compares the two streams separately, so no
test sees it.

## Fix

Declare the reference in SPEC.md: interleaving across streams follows Julia writing to a pipe, and file
redirection is a stated difference. Then emit each write as it happens, in order. That is part of
streaming output (RFC 02), but the order can be fixed first, by recording the writes in sequence in the
effect list.

## Done when

The program above prints `1`, the warning, `2` through a pipe, and a conformance check compares the merged
stream.
