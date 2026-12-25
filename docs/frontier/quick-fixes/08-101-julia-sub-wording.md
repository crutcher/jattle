# Quick fix 08: #101 calls julia-sub "the completeness fragment"; it is a starting fragment

*Issue draft (an edit to #101's body), not filed. Checked 2026-12-23 against #101's body. Source: RFC 05, with its review's addition. Labels: `area:types`, `documentation`.*

## Problem

#101's last spike reads "Decidable subtyping (julia-sub) as the completeness fragment of the Types layer,
at M6." julia-sub (Belyakova, Chung, Tate, Vitek, PLDI 2024) is a decidable fragment of a formalism that
leaves out distributivity of tuples over unions, the diagonal rule, `Vararg` and nominal inheritance, as
"features not relevant to undecidability" (§3). Dispatch relies on all four, and without nominal
inheritance there is no `Int64 <: Integer`. A completeness theorem stated on julia-sub would not cover the
programs Verne must run.

## Fix

Reword the spike: "julia-sub as a starting fragment for completeness theorems; the Types layer states
completeness on named fragments, growing from julia-sub, with nominal inheritance added first". RFC 05 has
the longer argument.

## Done when

#101's spike text no longer calls julia-sub "the completeness fragment", and says that it leaves out
nominal inheritance.
