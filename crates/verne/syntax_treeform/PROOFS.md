# syntax_treeform: proof ledger

What `syntax_treeform` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `syntax_treeform.project` | `project` is `specs.project`: the tree that JuliaSyntax's `SyntaxNode` shows of nodes in postorder over a source, or none if they aren't one tree | proved: `project` | |
| `syntax_treeform.head_text` | `head_text` is `specs.head_text`: a head with the suffixes of its flags, as `untokenize(head)` writes them | proved: `head_text` | |
| `syntax_treeform.number_text` | `number_text` is `Number.number_text`: a number literal's leaf, `repr` of its value (integers, and `Float64` through base's `print_float`) | proved: `number_text` | |
| `syntax_treeform.leaf_text` | a string's, a character's and a name's leaf are `string_text`, `char_text` and `name_text`: `repr` of `syntax`'s decoded value, or `✘` where it has none | proved: `leaf_text` | |
| `syntax_treeform.error_head` | `error_head` is `specs.error_head`: whether a head's kind is an error | proved: `error_head` | |
| `syntax_treeform.julia` | the spec is JuliaSyntax's: on the parse corpus, the projection of each parse is the `.tree` that `tree.jl` wrote, but the known differences, which are listed by cause | checked: `projects_as_julia` | `syntax_treeform.project` |
| `syntax_treeform.programs` | small programs project as `tree.jl` gives them under Julia 1.14.0-rc1, each head suffix is written as `untokenize` writes it, nodes that aren't one tree give none, numbers show as JuliaSyntax shows them, and strings, commands and characters with escapes project as `tree.jl` gives them | checked: `projects_programs_as_julia_does`, `writes_each_flag`, `refuses_what_is_no_tree` and `shows_numbers_as_julia_does` | `syntax_treeform.project`, `syntax_treeform.head_text`, `syntax_treeform.number_text` |
| `syntax_treeform.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a test); a caller's proof uses both | proved: `marks` | |
