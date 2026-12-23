# RFC 07 review: the experiments

Opus review of 2026-12-23, against `7f00e9a` (which `main` still was) and Julia 1.14.0-rc1. What was
measured is kept apart from what is forecast. The RFC is
[../../rfcs/07-staged-top-level.md](../../rfcs/07-staged-top-level.md).

## 1. The `Name` record, by reading

**Route.** When the review started, four Bazel servers were running and the load average was 77, so the
brief's rule sent this spike to reading. Later the load dropped (two servers, 89 GB free), but a build
from this worktree would be cold (no shared disk cache), and a record `Name` also needs the Rattle code
(`lib.rt`'s `Core`, `scopes.rt`'s frames) changed before any proof is checked, so the build spike does not
fit a session either. What it would take is at the end of this section.

**The question the spike answers.** If `Name` became `{bytes, layer}` late, which specs and proofs would
change? Every claim below was read at `7f00e9a`.

**Where a layer is needed.** In JuliaLowering a layer is read only to resolve scopes: `NameKey(name,
layer)` (`JuliaLowering/src/bindings.jl:173-180`) keys the scope tables (`scope_analysis.jl:118-277`).
After resolution a name is a local (a binding id) or a global `(module, name)`. Verne's pipeline has the
same cut: `Desugar`'s `Core` and `Scopes`' frames hold names; `Res`, `Lower`, `Reval` and the IR hold slot
ids, global names and display names. The IR's global already carries a module
(`ir/specs/Lib.antt:21-24,31`: `global : Module → List ℕ → Operand`, `Module = main | base | core`).

**The `List ℕ` lines of `lower/specs`, classified** (the RFC's counts are right; their meaning differs):

| File | Lines with `List ℕ` | Identifiers before resolution (need a layer) | After resolution, or not a name |
|---|---|---|---|
| `Desugar.antt` | 56 | about 46: variables (`ref`, `assign`, `decl_*`, `let_in`, `next_elem`, `next_outer`, `param` and their helpers, about 27 lines), and the type and function names a signature or definition resolves (`tname`, `tcurly`, `tva`, `fn_decl`, `method`, `type_decl`, `struct_decl`, `curly_ok`, `type_sig`, about 12); struct field lists mix a symbol and a type | about 10 symbols that are never resolved: keyword names (`quoted`, `entry_name` … `has_dup`, #397), operator text (`named`, `op_of`), field names |
| `Scopes.antt` | 43 | about 25: `Direct`, `Frame.binds`, `in_frame`, `lookup`, `top_global`, `has`, `open_*`, `first_assign`, `read`, `write`, `outers`, `params`, `first_dup`, `param_binds` | about 18: `Res`'s globals (`global`, `set_global`, `take_global`, the definitions' names), display names (`State.names`, `warns`, `Error`), symbols (`r_quoted`, `r_named`), and two lists of binding ids (`block`, `Opening.ids`) |
| `Lower.antt` | 19 | none | globals (`read_global`, the definitions), slot names for display, ids (`newvars`) |
| `Reval.antt` | 13 | none | builtin and callee names, globals, display names, ids (`undefine`) |
| `Run.antt` | 5 | none | the known globals' names, warnings |

Names are compared in seven spec helpers, all in `Desugar` and `Scopes`: `has`, `in_frame`, `lookup`,
`top_global`, `first_assign`, `mem`, `first_dup`; and in the code, five `same` calls
(`scopes.rt:187,225,358`, `lib.rt:862,1499`).

**Proofs in `lower/proofs` that state, compare or destruct a pre-resolution name:**

| Proof | What it does with names | With a record `Name` |
|---|---|---|
| `Front.antt:142-279`: `glob`, `NoLocals`, `res-flat`, `NoLocalBinds`, `in_frame-snoc`, `nolocal-snoc`, `open-assigned-top`, `nolocals-top`, `resolve-flat` | A flat (M4) statement resolves every name to a global. Two of the nine compare names (`same a x` in `in_frame-snoc`, `nolocal-snoc`) | Types change; the comparison becomes name equality; `glob (ref x)` projects the bytes |
| `Invariants.antt:251-261,459-461`: the loop invariants of `in_frame`, `lookup`, `top_global`, `has`, `mem` | Stated through the spec functions | Likely unchanged (they name no type) |
| `Front.antt:1385` `sym-corr`, `:1899` `lower_stmt-m4` | Relate `eval`'s read of `a.sym n` to `reval`'s `global n` | Unchanged if a parsed name's layer is the base layer and `glob` projects the bytes (the projection reduces on a record literal) |

Every other proof file (`Refine` 5,078 lines, `Reval`, `RevalLen`, `RevalKw`, `RevalUnpack`, `Tuples`,
`Kwargs`, `Lines`, `EvalFuel`, `Lower`, `Run`) works after resolution, on keyword names, or on the AST,
and needs no change for layers. Three of them compare names that are globals or builtins
(`Refine.antt:719` `Callable`, `:3317-3320` `end`/`begin`; `Front.antt:82-118` the global store), which
modules (M11), not hygiene, will change.

**The cost the RFC's spike leaves out: where the layer enters.** Macro expansion produces trees whose
identifiers carry layers, and `desugar` reads `ast`'s `Expr`, whose identifier is
`sym : List ℕ → Span → Expr` (`ast/specs/Lib.antt:38`). Putting the layer in `sym` changes its arity:
`Desugar.antt` matches `e_sym` 32 times, `Front.antt` matches `a.sym` 88 times, and `eval`'s tree evaluator
matches it too. Putting it in the node's annotation, as JuliaLowering's `SyntaxContext` does
(`base/syntax.jl:19-25`), leaves those patterns alone: only the places that build a `Span` literal change.

**Count (forecast, from reading).** Done now or done at M12, a record `Name` changes about 70 spec lines
in two files, nine definitions and lemmas in one proof file, and two code files; plus, at M12, the entry
route above. What grows in between is what M7's closures (lambda scopes, captured variables), M9's static
parameters and M10's `catch` variables add to `Desugar` and `Scopes`. By the RFC's own criterion ("few
proofs break, because the specs already go through a few helpers"), this refutes the urgency of the record;
it does not refute an `abbrev` placed before closures, which costs one session of renaming and makes the
later sweep a search instead of this classification.

**What the build spike would take.** One session with a warm cache: add `abbrev pub Name` to
`Desugar.antt` and use it in the about 70 lines above (`bazel build //crates/verne/lower`; an abbreviation
unfolds, so nothing should break); then change it to `record Name { bytes : List ℕ; layer : ℕ }` and the
code's `Vec<u8>` names to a `Name` struct in `lib.rt` and `scopes.rt`, and count the open goals. Run it after
#740's last layer lands, since #740 edits the same lines.

## 2. Load-shaped benchmarks (measured)

**Setup.** The binary `bazel-bin/crates/verne/cli/verne/verne`, built from `main` at 04:41 on 2026-12-23
(`main` was `7f00e9a`, so it matches the commit reviewed). Times are CPU seconds (user + sys), the median
of three runs, under `nice -n 19 taskset -c 16-31` on a machine with load average 11-77: treat them as
±20%. `perf` is not permitted on this machine (`perf_event_paranoid` = 4), so time is split by subtraction
over three variants of each program ([slice_a.py](slice_a.py)): *parse* (an undefined name first: the whole
file is parsed and converted, then the run stops), *lower-only* (each definition inside `if false … end`:
lowered, never defined), and *full*. A stray `)` first was not usable as the parse variant: the CLI's
syntax-error path took longer than lowering the whole file.

**Rechecks of the base report's runs** ([run.py](run.py) on the regenerated `research/probes/base/gen.py`
files):

| Program | Base report | This review |
|---|---|---|
| 4,000 / 8,000 / 16,000 one-method functions | 0.38 / 1.08 / 3.7 s | 0.40 / 1.24 / 3.89 s |
| 1,000 / 4,000 / 8,000 methods of one function, 100 calls | 0.45 / 3.4 / 11.9 s | 0.45 / 5.05 / 10.82 s (8,000: one run) |

**Slice-A-shaped programs.** Slice A is 2,995 statements, 35,095 lines and 6,016 methods (rechecked with
`cnt.jl` and `cnt3.jl` against the tag). The generated programs use only what the binary runs (no strings,
`const`, keyword methods or field access), with tables of 1,206, 288 and 258 methods (the sysimage's
`kwcall`, `iterate` and `show`) and a Zipf tail, bodies of one to seven lines, 75 types, 150 globals and
20 calls. `a3k` matches slice A in lines and methods, with more, smaller statements.

| Program | Statements | Methods | Lines | Parse | Lower-only | Full | ≈ Lower | ≈ Define |
|---|---|---|---|---|---|---|---|---|
| `a_half` | 3,593 | 3,398 | 19,596 | 0.31 | 0.40 | 0.53-0.62 | 0.09 | 0.17 |
| `a3k` | 6,786 | 6,591 | 37,951 | 0.59 | 0.74 | 1.44-1.64 | 0.15 | 0.8 |
| `a_dflt` (defaults) | 5,980 | 6,591 | 33,321 | 0.51 | 0.66 | 1.64 | 0.15 | 1.0 |
| `a_dbl` | 13,310 | 13,115 | 75,464 | 1.12 | 1.44 | 4.74 | 0.3 | 3.3 |

**Read.** Parse is linear, about 16 µs a line; lowering is linear and small, about 25 µs a statement;
defining grows by about four times per doubling, and at slice A's size is half the time or more. A
slice-A-shaped load takes about 1.5 s today. With defining made linear (RFC 10's stage 1: indexed globals
and per-function method tables), it would take well under a second (parse 0.6 s plus lowering). All of
`Base.jl`'s closure (119,984 lines, `cnt.jl`) would spend about 2 s in the parser alone at today's rate, so
loading all of Base needs a faster parser or an image whatever lookup does; slice A doesn't.

**Not measured.** Macro expansion (about 1,200 docstrings in `Base.jl`'s closure become macro calls),
strings, modules, parametric methods (specificity among `where` methods costs more per insert), and Base's
own top-level computation.

## 3. Probes (Julia 1.14.0-rc1)

| Probe | Shows |
|---|---|
| [probes/layers.jl](probes/layers.jl) | Two expansions of macros from one module give two distinct locals named `tmp` (`slotnames` `[#self#, tmp, tmp]`): a layer is an identity, not the value `{mod, escaped}` |
| [probes/macro_world.jl](probes/macro_world.jl) | A macro body prints, defines a global and throws. A method an earlier macro of the same top-level statement defined is not visible to a later one (`MethodError`) under JuliaLowering; with [probes/flisp.jl](probes/flisp.jl) (flisp lowering on the same build) it is |
| [probes/trace_getindex3.jl](probes/trace_getindex3.jl) | Non-scalar indexing with one or two indices reaches the hand-written `@eval` methods (`multidimensional.jl:1037,1041`; `_unsafe_setindex!` likewise at `:1075,1079`); three or more reach the generator at `:1032` |
| [probes/evalpoly.jl](probes/evalpoly.jl) | The optionally generated `evalpoly(::Complex, ::Tuple)` gives the same bits in both branches on 10,000 random inputs, and under `--compile=yes` and `--compile=min` |
