# Quick fix 10: compare `MethodError` text up to renaming of world numbers (#773)

*Issue draft, not filed. Checked 2026-12-23 against #773's body. Source: RFC 08. Labels: `conformance`, `area:testing`.*

## Problem

#773 reports that Julia 1.14 prints a redefined type in a `MethodError` with raw world ages,
`@world(Point, 44544:44548)`. The numbers count every world the process made, Base's included, so Verne
can't reproduce them, and such programs are known differences today. #773 waits on upstream (#245).

## Fix

Don't wait. Compare these outputs up to a consistent renaming of world numbers: a per-program header
such as `# compare: worlds` makes the conformance harness replace each distinct number in
`@world(…, a:b)` by its order of first appearance, on both sides. Verne then prints the form with its
own world numbers. If upstream changes the text, only the expectation changes.

## Done when

#773's program is a conformance case compared up to world renaming, and the harness documents the
relation.
