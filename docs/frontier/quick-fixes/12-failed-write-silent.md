# Quick fix 12: a failed write makes `verne` exit 1 silently

*Issue draft, not filed. Checked 2026-12-23 with Julia 1.14.0-rc1 and the `verne` binary built from `main` that morning; the code rechecked at `4b500b9`. Source: foreign report. Labels: `bug`, `area:cli`.*

## Problem

When writing an effect fails, `main` returns 1 with no message (`crates/verne/cli/verne/src/main.rt:100-103`).
The foreign report said Julia "prints an `IOError`". Rechecking showed Julia's behaviour depends on the
target:

| `println(1)` with stdout | Julia 1.14.0-rc1 | `verne` |
|---|---|---|
| `> /dev/full` (a file) | exit 0, and `error in running finalizer: Base.SystemError(prefix="close", errnum=Int32(28) …)` with a native backtrace on stderr | exit 1, nothing on stderr |
| a pipe whose reader has gone | `ERROR: LoadError: IOError: write: broken pipe (EPIPE)` with a stack trace, exit 1 | depends on timing: output is written in one piece at the end, so it often succeeds |

## Fix

Decide what to match. Suggested: on a pipe, print Julia's `IOError: write: broken pipe (EPIPE)` report
and exit 1; to a file, state the difference (Julia's exit 0 there comes from a buffered stream failing in a
finalizer) and print a one-line error with exit 1. In both cases say something on stderr. Once output
streams (RFC 02), the pipe case becomes reachable mid-run.

## Done when

No write failure is silent, and SPEC.md states the file case if it differs from Julia.
