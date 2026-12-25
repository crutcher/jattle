# Behavior variants: where Verne fixes Julia

Verne copies Julia 1.14.0-rc1's behavior, bugs included, except where
[ADR 0001](../adr/0001-fix-proven-julia-bugs/README.md) lets it fix a bug that is proven, recorded and
has an obvious fix. Each such fix is a case, written up in this folder. Julia's own bugs, fixed or
not, are issues labelled [`upstream-julia`](https://github.com/crutcher/verne/issues?q=label%3Aupstream-julia).

Differences that aren't fixes live elsewhere: a feature Verne doesn't have yet stops with "not
supported by verne yet", and conformance's `known_differences.txt` lists (`tests/conformance/`) hold
each program whose output differs, with its reason.

## Fixes in Verne: the cases

`tools/typescript/src/adr_cases.ts` is the list, with where each case is encoded (a spec, a test, a
conformance file); presubmit checks that this table, the write-ups and those places agree with it.
Add a case there first, then its write-up here.

| Case | Bug | Issue |
|---|---|---|
| [0001](0001-overlong-utf8-after-word.md) | The lexer throws on a word followed by an overlong UTF-8 encoding (closed: fixed in Julia 1.14) | #45 |
| [0002](0002-prime-after-closing-delimiter.md) | A `'` after a closing quote opens a character, swallowing the code after it | #47 |
| [0003](0003-prime-after-suffixed-prime.md) | A `'` after a suffixed adjoint opens a character, swallowing the code after it (new in 1.14) | #370 |
| [0004](0004-unsound-tuples-of-unions.md) | `<:` is unsound on tuples of unions | #540 |
| [0005](0005-no-vararg-length-split.md) | `<:` doesn't split a `Vararg` on the left by length | #579 |
| [0006](0006-kind-cover-over-tuples.md) | `<:` isn't transitive through `Type{T}`'s kind cover over tuples | #598 |
| [0007](0007-closer-at-first-byte.md) | A file whose first byte is `)` or `]` fails with an `AssertionError`, not a `ParseError` (new in 1.14) | #537 |
| [0008](0008-bigint-second-sign.md) | `parse(BigInt, …)` accepts a second sign and inner spaces that every other integer type rejects | #189 |

## Fixes in the fork's Julia

The maintainer's fork of Julia ([`napes/julia`](https://github.com/napes/julia), checked out at
`~/git/julia`) carries a fix for many of these bugs on `verne/1.14-patches`, on top of
`verne/base-1.14.0-rc1`. A patch fixes Julia; a case fixes Verne. Where Verne has no case, it follows
1.14.0-rc1, bug included, until a case is written. Refresh this table when the branch changes
(`git -C ~/git/julia log --oneline origin/verne/base-1.14.0-rc1..origin/verne/1.14-patches`).

| Patch | What it fixes | Issue | Verne |
|---|---|---|---|
| `a05a1add42` | JuliaSyntax: Lex `'` after a string or command as an adjoint | #47 | case [0002](0002-prime-after-closing-delimiter.md) |
| `0b6769dbbb` | gmp: Reject extra signs and inner whitespace when parsing a `BigInt` | #189 | follows 1.14.0-rc1 |
| `10b51201dc` | JuliaSyntax: Lex `'` after a suffixed adjoint as an adjoint | #370 | case [0003](0003-prime-after-suffixed-prime.md) |
| `657bd61fc7` | JuliaLowering: Accept an empty span at the first byte | #537 | follows 1.14.0-rc1 |
| `91eb7bf300` | subtype: Give each choice on the left the same meaning in every pass | #540 | case [0004](0004-unsound-tuples-of-unions.md) |
| `7f0cb414ac` | subtype: Split a tuple of any length over a union | #579 | case [0005](0005-no-vararg-length-split.md) |
| `0bd8bb5ee4` | subtype: Apply the kind cover to the elements of a tuple | #598 | case [0006](0006-kind-cover-over-tuples.md) |
| `1646cda8b7` | errorshow: Explain `@world(T, ages)` in a `MethodError` | #773 | follows 1.14.0-rc1 |
| `519c0a7103` | errorshow: Don't contradict "no constructors have been defined" | #775 | follows 1.14.0-rc1 |
| `12462a8138` | show: Print type-valued arguments in errors as `Type{T}` | #776, #916 | follows 1.14.0-rc1 |
| `39cf8de6d7` | types: Substitute into internal `Intersect` nodes | #915 | follows 1.14.0-rc1 |
| `eb248fd61d` | math: Round the last step of `x^n` once for `Float64` | #917 | follows 1.14.0-rc1 |
| `9c772f4a09` | broadcast: Keep the exact type when inferring the element type | #918 | follows 1.14.0-rc1 |
| `dae808adfb` | promotion: Give `promote_typejoin_union` a right answer for `Type` | #918 | follows 1.14.0-rc1 |
| `2de6e445ac` | subtype: Compare the declared bounds of a type variable | #926 | follows 1.14.0-rc1 |
| `244db88cb2` | lowering: Keep the box of a captured variable that a loop reassigns | #936 | follows 1.14.0-rc1 |
| `a7a4174cb2` | lowering: Don't count an assignment that a labeled break skipped | #937 | follows 1.14.0-rc1 |
| `3ca138a732` | JuliaLowering: Let a macro assign to a global it declares | #939 | follows 1.14.0-rc1 |
| `9f5d58f6c2` | subtype: Keep static parameters within each other's bounds | #944 | follows 1.14.0-rc1 |
| `2ea23bc5ff` | lowering: Visit the value of a labeled break | #951 | follows 1.14.0-rc1 |
