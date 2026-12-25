# unicode: proof ledger

What `unicode` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `unicode.lookup` | `lookup` gives the run value of the linear spec, for any sorted table that starts at 0 | proved: `lookup` | |
| `unicode.print` | `is_print` is the spec's `is_print`: the generated table's run value is 1 | proved: `print::is_print` | `unicode.lookup` |
| `unicode.julia` | the generated `isprint` table is Julia 1.14's `isprint` on every code point | checked: `known_values`; the generator reads Julia's `isprint` on every code point, and presubmit's `tools/typescript/src/generated.ts --check` reruns it; the built lookup compared with rc1 on all 1,114,112 code points by hand (#1065's `compare.jl`) | `unicode.print` |
| `unicode.category` | `category::code` is the spec's `code`: the generated table's run value, Julia's `category_code` on code points 0 to 0x1fffff, and 30 past U+10FFFF | proved: `category::code` | `unicode.lookup` |
| `unicode.classes` | `classes::is_space`, `is_letter`, `is_numeric`, `is_punct` and `is_assigned` are `specs.Classes`' transcriptions of Julia 1.14's `isspace`, `isletter`, `isnumeric`, `ispunct` and `isassigned` on the category | proved: `is_space` | `unicode.category` |
| `unicode.category_julia` | the generated category table is Julia 1.14's `category_code` on every code point from 0 to 0x1fffff | checked: `category_known_values`; also `classes_known_values`; the generator reads Julia's `category_code` on every code point, and presubmit's `tools/typescript/src/generated.ts --check` reruns it | `unicode.category` |
| `unicode.grapheme_table` | `grapheme_table::property` is the spec's `property`: the generated table's run value | proved: `property` | `unicode.lookup` |
| `unicode.grapheme_step` | `grapheme::simple`, `next_bc` and `step` are `specs.Grapheme`'s `simple`, `next_bc`, `step_break` and `step_state`: utf8proc 2.12.0's `grapheme_break_simple` and the body of `utf8proc_grapheme_break_stateful`, with its state | proved: `step` | |
| `unicode.grapheme_break` | `grapheme::is_break` is that step on the table's properties of its two code points: Julia's `isgraphemebreak!` on code points | proved: `is_break` | `unicode.grapheme_table`, `unicode.grapheme_step` |
| `unicode.grapheme_simple` | the decision of the rules that need only the character before, utf8proc's `grapheme_break_simple` | proved: `simple` | |
| `unicode.grapheme_next` | the boundclass the state keeps after a character | proved: `next_bc` | |
| `unicode.grapheme_uax29` | the machine, run along any text of code points from state 0, breaks exactly where UAX #29's rules (Unicode 18.0.0, GB1 to GB999, each looking back over the text) do: `lemmas/Grapheme.antt`'s `breaks-are-rules`, from `run-is-along` for every text whose properties fit and `property-fits`, which rests on every table value fitting, by computation (`table-fits`) | proved: `breaks-are-rules` | `unicode.grapheme_break` |
| `unicode.grapheme_julia` | the grapheme table is Julia 1.14's: each value read from `isgraphemebreak!`'s state after `a` and the code point, on every code point; `step` and `is_break` agree with `isgraphemebreak!` on every step from every state it reaches (24 and 0) on a code point of each of the table's 19 values, and along 1,000 texts | checked: `grapheme_steps`; also `grapheme_texts` and `grapheme_known_values`, on samples that the generator writes from Julia, and presubmit's `tools/typescript/src/generated.ts --check` reruns it | `unicode.grapheme_break` |
| `unicode.bidi_step` | `bidi::start`, `step` and `balanced` are `specs.Bidi`'s: JuliaSyntax's `init_bidi_state`, `update_bidi_state` on a code point, and `state == init_bidi_state`, with each `Int` count a 64-bit word | proved: `step` | |
| `unicode.bidi_julia` | `step` along a text is Julia 1.14's `update_bidi_state` along it: both counts, on 500 texts of the nine characters, line feeds and others, and on known values | checked: `bidi_texts`; also `bidi_known_values`, on samples that the generator writes from Julia, and presubmit's `tools/typescript/src/generated.ts --check` reruns it | `unicode.bidi_step` |
| `unicode.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a test); a caller's proof uses both | proved: `marks` | |
