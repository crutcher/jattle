# RFC 07 review: the experiments

Two passes, both by Opus, and both keep what was measured apart from what is forecast. The RFC is
[../../rfcs/07-staged-top-level.md](../../rfcs/07-staged-top-level.md).

- **The review** of 2026-12-23, against `7f00e9a` and Julia 1.14.0-rc1: sections 1 to 3.
- **The follow-up's research phase**, the same day, by reading and probing with no builds, against `1bde1a2` and
  rc1: the recount in section 1, and sections 4 to 10.

Each probe runs as `julia +1.14.0-rc1 --startup-file=no probes/NAME.jl`, and under flisp's lowering as
`… probes/flisp.jl probes/NAME.jl`. The research phase's outputs are in [probes/expected/](probes/expected/)
(standard output alone, for those that also warn). Every probe of the research phase was run on 1.14.0-rc1 as edition
1.14. Where another version was run to compare, its output's name says so.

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

**What the build spike would take** (as the review saw it; #740 has landed since). One session with a warm cache: add
`abbrev pub Name` to `Desugar.antt` and use it in the about 70 lines above (`bazel build //crates/verne/lower`; an
abbreviation unfolds, so nothing should break); then change it to `record Name { bytes : List ℕ; layer : ℕ }` and the
code's `Vec<u8>` names to a `Name` struct in `lib.rt` and `scopes.rt`, and count the open goals. Run it after
#740's last layer lands, since #740 edits the same lines.

### Recount at `1bde1a2` (2026-12-23, research phase)

By reading, line by line: [names.md](names.md) has every `List ℕ` line with its class. `Desugar.antt`,
`Scopes.antt`, `lib.rt` and `scopes.rt` haven't changed since `4b500b9`; #864 changed proofs, `Reval` and
`Run`.

| What changes | Review's forecast | At `1bde1a2` |
|---|---|---|
| Spec lines that name an identifier before resolution (the abbreviation) | about 70: 46 in `Desugar`, 25 in `Scopes` | **65: 43 of `Desugar`'s 58, 22 of `Scopes`' 43** |
| Lines that only a record changes | not counted | about 23 places that project the bytes (18 in `Scopes`, 5 in `Lower`), and the literal names (`Desugar.antt:271,575,576`, `Scopes.antt:396`) |
| Code (the record) | two files | about 103 lines in **three** files: `lib.rt` 53, `scopes.rt` 45, `linearize.rt` 5 |
| Proofs (the record) | nine definitions and lemmas of `Front.antt` | the same nine, at `:147-272`; seven change in text (`res-flat` and `resolve-flat` name only known globals) |
| New constructors since `4b500b9` | — | none; no static parameters yet |

Two things the review missed:

- **Lowering reads names that nothing has resolved.** A signature's and a field's types are `PType`s. They pass
  through `Res` as they were written (`Scopes.antt:133,140`), and `Lower` turns each into a global of `Main`
  (`type_op`, `Lower.antt:589-594`; `converts` compares one with `Any`, `:663-666`; in the code
  `linearize.rt:1211-1222,1379`). So the review's "none of `Lower`'s" is right of the `List ℕ` lines and wrong
  of the file. `x::T` in a macro's method needs `T`'s layer, and M9's static parameters need `T` looked up as
  a local. Both ask for the same change: `resolve` should resolve `PType`s, and leave `Lower` only globals and
  static parameters.
- **Two more helpers compare names:** `curly_ok` (`Desugar.antt:270-271`) and `converts`. Both compare
  with literals, so under a record they project the bytes. A hygienic `Any` that a macro's module rebinds would
  then be misread, as a user's own `Any` already is.

**The layer's route, counted.**

| Route | Sites |
|---|---|
| A new argument of `ast`'s `sym` | 193 lines (203 occurrences) in 11 files: `Desugar.antt` 33, `Front.antt` 87, `lower/src/lib.rt` 36, and 37 in `ast`, `eval`, two proof files, a driver and a test ([symcount.py](symcount.py)) |
| Beside the span (`ast/specs/Lib.antt:31-33`, `ast/src/lib.rt:44-47`) | 10 literals that build a `Span` (`ast/specs/Lib.antt:264,268`, `ast/src/lib.rt:633,643`, `Desugar.antt:219,383`, `lower/src/lib.rt:707,709,711,1140`) and the model at `ast/src/lib.rt:51`; no pattern takes one apart |

The second is not free in `Desugar`: about 21 of its 33 `e_sym x _` patterns use `x` as an identifier and
would have to bind the span they now ignore, and so would the matching arms of `lib.rt`. No proof pattern
changes. It still wins: about 55 lines in four files, against 193 in 11.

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

**Slice-A-shaped programs.** Slice A is 4,501 statements, 35,095 lines and 6,016 methods (`cnt3.jl` against the tag,
and [probes/base_counts.jl](probes/base_counts.jl); the review had 2,995 statements, from a script that misparsed,
§5). The generated programs use only what the binary runs (no strings, `const`, keyword methods or field access), with
tables of 1,206, 288 and 258 methods (the sysimage's `kwcall`, `iterate` and `show`) and a Zipf tail, bodies of one to
seven lines, 75 types, 150 globals and 20 calls. `a3k` matches slice A in lines and methods, with half as many
statements again, and smaller ones.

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
`Base.jl`'s closure (138,176 lines) would spend about 2.2 s in the parser alone at today's rate, so
loading all of Base needs a faster parser or an image whatever lookup does; slice A doesn't.

**Not measured.** Macro expansion (about 2,200 docstrings in `Base.jl`'s closure become macro calls),
strings, modules, parametric methods (specificity among `where` methods costs more per insert), and Base's
own top-level computation.

## 3. Probes (Julia 1.14.0-rc1)

| Probe | Shows |
|---|---|
| [probes/layers.jl](probes/layers.jl) | Two expansions of macros from one module give two distinct locals named `tmp` (`slotnames` `[#self#, tmp, tmp]`): a layer is an identity, not the value `{mod, escaped}` |
| [probes/macro_world.jl](probes/macro_world.jl) | A macro body prints, defines a global and throws. A method an earlier macro of the same top-level statement defined is not visible to a later one (`MethodError`) under JuliaLowering; with [probes/flisp.jl](probes/flisp.jl) (flisp lowering on the same build) it is |
| [probes/trace_getindex3.jl](probes/trace_getindex3.jl) | Non-scalar indexing with one or two indices reaches the hand-written `@eval` methods (`multidimensional.jl:1037,1041`; `_unsafe_setindex!` likewise at `:1075,1079`); three or more reach the generator at `:1032` |
| [probes/evalpoly.jl](probes/evalpoly.jl) | The optionally generated `evalpoly(::Complex, ::Tuple)` gives the same bits in both branches on 10,000 random inputs, and under `--compile=yes` and `--compile=min` |

## 4. Which world a macro runs in (research phase, 2026-12-23)

[probes/macro_worlds.jl](probes/macro_worlds.jl) on 1.14.0-rc1, under JuliaLowering (the default) and under
flisp (through [probes/flisp.jl](probes/flisp.jl)). Outputs are in [probes/expected/](probes/expected/).

| In one top-level statement | JuliaLowering | flisp |
|---|---|---|
| `begin h() = 1; @use end`: the block's own earlier statement | `UndefVarError` | the same |
| `begin @eval h() = 1; @use end` | `UndefVarError` | the same |
| `begin macro m() … end; @m end` | `UndefVarError` | the same |
| `h() = 1; @use` on one line, or two statements of a module | works: each is a statement of its own | the same |
| `begin @def; @use end`, where `@def`'s body defines `h` by `Core.eval` or `@eval` | `MethodError` | **works** |
| the same with a new global | `UndefVarError` | **the new value** |
| the same with a `const` redefined, or a macro redefined | the old value, the old macro | **the new** |
| the same with an assignment to a global that exists, or a change to a heap object | the new value | the same |
| one body: `@eval h() = 1; h()` | `MethodError` | the same |
| one body: `@eval h() = 1; invokelatest(h)` | works | the same |
| the expansion's code calls what the body defined | works: the code runs after, in the latest world | the same |
| the expansion is `Expr(:toplevel, :(h() = 42), :(@use))` ([probes/old_worlds.jl](probes/old_worlds.jl), 6) | works: its parts are statements, each lowered in its own world | the same |
| the same with `:block` | `UndefVarError` | the same |

Two macros of one statement report the same `tls_world_age()`, which is the counter when the statement began,
though a definition between them moved the counter.

**Why, in the source** (at the tag):
- A statement comes to the lowerer from `Core.eval` (`base/loading.jl:3692`, `src/toplevel.c:830-866`), which
  calls `__script_exit_eval` (`JuliaLowering/src/hooks.jl:40-48`). `_eval` reads the world counter once for each
  statement, just before lowering it (`eval.jl:851-855`). `expand_macro` finds the macro's method in that
  world and runs it there (`macro_expansion.jl:241,247,264`).
- flisp is passed world `~0` (`toplevel.c:608,675,915`), and each macro runs in the smaller of that and the
  counter as it stands (`src/ast.c:998-1001`): the latest.
- JuliaLowering is passed `~0` too by the C entry (`jl_lower`), and then its macros run in the latest world
  as flisp's do (`runtime.jl:375-382`, whose comment says "still reached by `Meta.lower` and others; TODO
  deprecate"). `jl_parse_eval_all` is one of the others.
- **An expansion can be several statements.** One whose head is `toplevel` (or `module`) is run part by part, and each
  part is expanded and lowered when it is reached. Base does this in `deprecated.jl:218,228`. So flattening a file
  into statements before anything runs, as `Run.antt`'s `flat` does (`:144-146`), isn't enough once macros exist.

**Hygiene.** [probes/hygiene.jl](probes/hygiene.jl):
- A quote's own names are locals of the expansion, with the name the source gives them: `slotnames` shows `tmp`
  twice, and an `UndefVarError` prints the plain name. A free name is a global of the macro's module, an
  escaped one belongs to the caller.
- `macroexpand` has to print layers, and it does so by renaming: `var"#1#tmp"`. The number is a count
  (`gensym`), so it is RFC 08's Relation.
- Two differences between the lowerers, at top level. An unescaped `x = 1` or `const x = 1`: flisp makes a
  global under a mangled name (`#10#topv`), and JuliaLowering a local, which its comment says it may
  revisit (`scope_analysis.jl:340-342`). And an unescaped `f() = 1` inside an expansion's `toplevel`: flisp makes
  the plain `f`, and JuliaLowering doesn't (`old_worlds.jl`, 7).
- `global x = 1` and `struct T` make the plain name in both. So does `f() = 1`, if it is the whole expansion. Inside a
  quote's block it makes no plain name in either.
- `@eval` in a macro's body evaluates in the macro's module, not in `__module__`.

## 5. Does Base depend on flisp's macro world? (research phase)

[probes/base_macro_world.jl](probes/base_macro_world.jl) reads the include closure of `boot.jl` and `Base.jl` at
the tag (199 files, 138,176 lines, 14,076 top-level statements; and `Compiler`, `JuliaSyntax` and `JuliaLowering`,
which are included by a computed path: 61 files, 49,282 lines, 3,300 statements). The two worlds can differ only
in a statement where a macro changes the world as it expands, and a later macro of the statement reads that.

- **By running:** every macro call in the closure, those inside quotes too, was expanded in its own module
  under flisp, with the world counter read before and after. **9,819 of the 9,889 calls expanded, and none
  moved the counter.** The other 70 are pieces of quoted templates (`@nloops` over an interpolated size, `@doc` of an
  interpolated name), which don't expand alone. `@main`, which defines a global as it expands, does move it, so the
  check can fail.
- **First use:** a macro might set its module up on first use, which the image has already done for Base. Each of
  105 macros was also expanded in a module that has seen none: none moved the counter.
- **By reading:** of 211 macro definitions, three evaluate in their own bodies. `@static` and `@enum` evaluate an
  expression the caller wrote (a condition, a base type), and `@main` defines a global. Base calls `@main` nowhere.
- **So 0 of 17,376 statements depend on flisp's macro world.** 1,555 have two macro calls or more, and could have.

**Limits:** the calls were expanded in the finished image, not while Base was being built. Seven small files that the
build generates (`build_h.jl`, `pcre_h.jl` and others), included by a computed path, are left out.

*Correction, of this section's first version and of the base report's scripts.* On rc1, `Meta.parseall` without `mod`
reads **edition 1.13's syntax** (`base/meta.jl:308-314`, `OLDEST_EDITION` in `base/boot.jl:1325`). A file with newer
syntax then ends early in an `:error` expression, and 40 files did, `int.jl` and `array.jl` among them. The scripts
also looked for an included file only beside the including one, though most of Base's are resolved in `base/`. This
script now passes `mod=Base`, tries both places, and stops if anything fails to parse. `research/probes/base/cnt.jl`
and `cnt2.jl` have both faults. [probes/base_counts.jl](probes/base_counts.jl) replaces them:

| | `cnt.jl`, `cnt2.jl` | Corrected |
|---|---|---|
| `Base.jl`'s closure: lines, statements | 119,984; 8,363 | 138,176; 14,076 |
| its definitions, docstrings, `const`, types, `for`, calls | 5,703; 1,208; 422; 205; 56; 60 | 9,345; 2,168; 718; 288; 107; 68 |
| Slice A: lines, statements | 35,095; 2,995 | 35,095; 4,501 |
| Slice A's macro calls, and names | 1,525; 37 | 1,881; 38 |
| docstrings; metadata; bounds checks; GC preserves; the rest | 509; 718; 185; 42; 71 | 653; 832; 252; 42; 102 |

A documented definition counts as a docstring here, and a documented module's statements count as statements.

**Macros written for the 1.14 edition.** [probes/new_macros.jl](probes/new_macros.jl): 26 macro methods of a running
rc1 take a `MacroContext`, against 238 that don't. Eight are JuliaLowering's own (seven macros). The other 18
belong to **14 macros of Base**: `@__FUNCTION__`, `@ccall`, `@cfunction`, `@eval`, `@generated`, `@goto`, `@inline`,
`@isdefined`, `@label`, `@locals`, `@noinline`, `@nospecialize`, `Experimental.@opaque` and `GC.@preserve`
(`JuliaLowering/src/syntax_macros.jl:18-344`). `expand_macro` looks for such a method first, whatever the caller's
edition (`macro_expansion.jl:240-252`), so an ordinary program's `@inline` or `@eval` runs the new one. The files
of Base itself define none.

## 6. Globals and `infer` (research phase)

[probes/infer_globals.jl](probes/infer_globals.jl): the element type of `[x + k for x in Int[]]`, by what `k` is.
The same under the default, `-O1`, `-O0` and `--compile=min`.

| `k` | Element type |
|---|---|
| `k = 1`, also when it never holds anything but an `Int` | `Any` |
| `const k = 1`; a function's or a type's name | `Int64`; the function's result, the type |
| `global k::Int = 1` | `Int64`: the declared type, not the value's |
| a non-`const` global that holds a function or a type | `Any` |
| `const k = 1` redefined as `1.5` | `Float64` from then on, in functions defined before too |
| `Core.declare_const(Main, :k, 1.5)` with no `latestworld` after it | still `Int64` until the statement ends |
| a local that a closure captures; one that is also reassigned | `Int64`; `Any` |

So `infer` needs three facts of a global (its binding's kind, the value if it is `const`, the declared type if
it has one) and the world to read them in, which is the caller's.

## 7. Binding partitions and world age (research phase)

Read at the tag; the observable parts probed ([probes/try_world.jl](probes/try_world.jl),
[probes/show_old.jl](probes/show_old.jl), [probes/world_bumps.jl](probes/world_bumps.jl)).

**What a partition is.** A binding (`src/julia.h:970-977`) has one value cell and a chain of partitions, newest first
(`:934-953`), each `[min_world, max_world] ↦ (kind, restriction)`. There are twelve kinds (`:854-900`).

| Kinds | The restriction holds | A read gives |
|---|---|---|
| constant (`const`, a function, a type, a module; imported; resolved by `using`) | the value | the value |
| global, assigned or typed | the declared type | **the binding's one cell**, whatever the world |
| declared by a bare `global x`; guard; ambiguous `using`; constant with no value | nothing | `UndefVarError` |
| imported from another module's binding | that binding | what it gives in the same world |
| backdated constant | the value | the value, with a warning, once for each binding |

- **So only the kind, a constant's value and a declared type have a world range.** A plain global's value has none:
  `g = 1; g = 2`, read in the world of the first, is 2 (`module.c:1027-1042`).
- **A gap in the chain** means "not resolved yet", and is filled from the `using` list
  (`module.c:60-84,278-431,533-560`).
- **Backdating:** the first constant of a name turns every older guard of it into a backdated constant, back to
  world 0 (`module.c:715-755`).

**How many worlds a statement makes** (`probes/expected/world_bumps.out`):

| Statement | Worlds |
|---|---|
| a `const`: new, or another value; the same value again | 1; 0 |
| the first assignment to a global; later ones | 1; 0 |
| `global x`; `global x::T`; `global x::T = v` | 1; 1; 2 (0 when repeated) |
| a function's first method; each method after, a redefinition too | 2; 1 |
| `f(x = 1)`; `f(; k = 1)`, new | 3; 5 |
| `struct S; x::Int; end`: new; the same again; another (one less, new, if no field has a type) | 4; 2; 3 |
| `abstract type`: new; the same again; another | 2; 0; 1 |
| `h = x -> x`, new | 3 |

flisp makes one more for `global x::T`, and is otherwise the same.

**When can a program read a partition that has closed?** Without `eval`, `invokelatest`, `invoke_in_world`,
macros or tasks, three ways were found (by trying each construct, so this is a search and not a proof):

1. **Printing a value or a type whose name has been rebound.** `show_type_name` (`base/show.jl:1193-1228`) asks
   `check_world_bounded` (`:1173-1191`), which walks the chain of the type's own name, from the newest, to the first
   constant that is a type under this one (`:1180`). If that partition is closed, it prints `@world(P, a:b)`. So a type
   whose name was rebound to a subtype of itself prints plainly (`old_worlds.jl`, 5). It never asks
   what world the task is in. So `println(p)` prints `@world(P, 44544:44547)(1)` for an old `p`, and not only a
   `MethodError` does.
2. **A `catch` at top level.** Entering a `try` saves the world and an exception restores it (`src/rtutils.c:273,309`;
   `src/interpreter.c:722-723`). Leaving normally doesn't (`:716-717`). So the `catch`, a `finally` run by an
   exception, and what follows in that statement see the constants, methods and types from before the `try`, and a
   global it made is undefined (one declared before by a bare `global x` isn't: it is a global already):

   ```julia
   const c = 1
   try; global const c = 2; error("stop"); catch; println(c); end   # 1; the next statement prints 2
   try; global z = 1; error("stop"); catch; println(z); end         # UndefVarError
   ```

   **It lasts until the next `latestworld`, and not to the statement's end.** Lowering puts one before a global
   assignment, a definition and a closure. So a `catch` that prints `f()`, assigns a global and prints `f()` again
   gives 1 and then 2 (`old_worlds.jl`, 1). A constant, function or type *first* made in the `try` is read as a
   backdated constant, with a warning.

   What `infer` answers is read in that world too: `[h(x) for x in Int[]]` in the `catch` is a `Vector{Int64}`, and in
   the next statement a `Vector{Float64}` (`old_worlds.jl`, 3).

   1.12.6, 1.13.5, rc1 and the nightly do this, under both lowerers. 1.10.11 and 1.11.9 print 2 and 1.
3. **An exception kept and shown later.** `MethodError` and `UndefVarError` carry the world they were thrown in, and
   their text compares it with the present: "The applicable method may be too new: running in world age …".

Everything else tried sees the newest: functions, default arguments, keyword sorters, closures and generators made
before a redefinition; the bodies of `begin`, `for`, `while` and `let`; finalizers and `atexit`.

**When a `struct` is another type** (`src/datatype.c:3147-3202`, `src/builtins.c:2781-2842`): another field name,
type-parameter name, mutability, supertype, field type or count of always-initialised fields. A field whose type
was itself redefined counts, though the text is the same. Another inner constructor doesn't.

**Verne at `1bde1a2`:**
- `Global {name, kind}` has one kind for each name, and no range (`eval/src/process.rt:57-79`). Only functions and
  methods advance `Defs.world` (`eval/src/define.rt:62-86`). A type, a constant and a new global don't.
- **It prints an old value as if it were a new one.** `show_old.jl` gives `P(1)`, `P` and `Tuple{P, P}` where Julia
  gives `@world(P, a:b)(1)`, `@world(P, a:b)` and `Tuple{@world(P, a:b), P}`
  ([probes/expected/show_old.verne.out](probes/expected/show_old.verne.out), the binary built at 21:18 on 2026-12-23),
  with no error up to the probe's `supertype` line. #773 records this for a `MethodError`'s candidates only. SPEC.md
  asks for "not supported" instead of different behaviour (its Conformance section).
- **An old type's constructor builds the new type.** After `Q = P` and a new `struct P` with an `x::Float64`, `Q(1)`
  is an old `P` in Julia (`old_worlds.jl`, 4). In Verne it is a new one, with the `Int` 1 in its `Float64` field. The
  constructor's `new` names its type as the global `P` (`lower/specs/Lower.antt:723`) and reads it when it runs.
- **Lowering emits no `latestworld` before a global assignment** (`Lower.antt:706,719`; `lower/README.md:126-128`), and
  only definitions emit one (`:626,648,684`). Nothing can tell until a `catch` can be in an old world.
- `catch` isn't reachable yet (M10), and neither is `const` (M11).

**Corrections to `docs/design/world-age.md`** (not edited here):
1. "Every change to it is scoped" leaves exceptions out: one caught at top level resets `cw` to the `try`'s.
2. "`[min, max] ↦ kind and value`" is right for constants only. For a global it is the declared type.
3. What advances `W`: a struct declared again does, for its constructors; a repeated `abstract type` doesn't; `export`,
   `module` and top-level closures do.
4. A new type is made by more than "a different layout" (above).
5. Backdated constants can be read without `eval`, in a `catch`.
6. A `struct` has three `latestworld`s, not two, and an `abstract type` two, not one: after the weak `global`, after the
   `const`, and after a struct's constructors.

## 8. Candidates for Julia bugs (research phase)

Not filed. The patches session decides. Each was run on rc1.

| Candidate | Repro | Seen | Expected | Source | Versions |
|---|---|---|---|---|---|
| **A top-level `catch` can't see what its `try` defined** | `try; global z = 1; error(); catch; println(z); end` | `UndefVarError`, and with a `const` or method redefined in the `try`, the old one | 1.11's: the new ones. The manual's page on world age doesn't mention it | `src/rtutils.c:309` | 1.12.6, 1.13.5, rc1, nightly; not 1.10.11, 1.11.9 |
| **An old type isn't marked when its name is rebound to a subtype** | `struct U end; u = U(); const U = Union{}; println(u)` | `U()` | `@world(U, a:b)()` | `cval <: tn.wrapper` at `base/show.jl:1180` | rc1 |
| **A deleted binding's value outlives it** | `x = 1; Base.delete_binding(Main, :x); global x::String; g() = x isa String; (g(), x isa String)` | `(true, false)`: `x` is still 1 | `x` undefined | `src/module.c:2101` doesn't clear the cell | rc1 |
| **A `typegroup` of types that refer to each other, declared again, makes new types** | the same `typegroup` twice, then `===` | `false` | `true`, as for one struct that refers to itself | `src/datatype.c:3178-3181` | rc1 |
| **An argument named `#self#` is replaced by the function** | `f(var"#self#") = var"#self#"; f(3)` | `f` | an error, as flisp's: "function argument name not unique" | `JuliaLowering/src/compat.jl:159-168` | rc1, nightly; not 1.13.5, nor flisp on rc1 |
| **`new` drops keyword arguments** | `struct S; a; b; S(a) = new(a; b=1); end; S(1)` | `S(1, #undef)` | an error, as flisp's | `desugaring.jl:3571-3582` | the same |
| **A quoted loop's last line number is its first** | the line nodes in the body of a quoted `for` whose `end` is two lines down | `[2, 2]` | `[2, 4]` | `base/syntax.jl:786-793` | the same |
| **A constructor with too few type parameters is accepted** | `struct S{T}; a::T; S(a) = new(a); end` | defined; a call throws `TypeError` | an error at the definition, as flisp's | not looked for | the same |

The last four were found by section 9's comparison. #939 is wider than its issue says (section 10). flisp alone has one
more: `Expr(:local, GlobalRef(m, :x))` in a hand-built block crashes it, where JuliaLowering gives an error (not rerun).

## 9. Two lowerers (research phase)

What JuliaLowering does and flisp doesn't, or the reverse, on code of the old editions, which is all of Base's and
every program's. (JuliaLowering keeps flisp's behaviour for each edition below its experimental one,
`JuliaLowering.jl:33`, `ast.jl:317`. The 1.13 and 1.14 editions differ in the parser only.) flisp is one switch away:
`JULIA_USE_FLISP_LOWERING=1` (`base/client.jl:713-716`). [probes/lowerers.jl](probes/lowerers.jl) has the rows marked †,
run both ways. The others were read or probed by a subagent and not rerun.

**What JuliaLowering reproduces on purpose** (`compat.jl`, unless said):

| Quirk | Where |
|---|---|
| A definition that is a macro's whole expansion names the macro module's global (#32026) | `:293-316` |
| All-underscore static parameters can be read (#60626), and so can the `_` of `[f(_) for _ in r]` (#18621) | `:243-291`, `:503-518` |
| `var"#self#"` reads the called function | `:159-168` |
| `if @generated` splits a method in two | `:170-191` |
| An unescaped `global x`, `struct T` or `abstract type T` in a macro declares in the *caller's* module | `desugaring.jl:103-131` |
| `(a = 1; b = 1) -> …` is an argument list; `x^2` is `literal_pow` only for the name `^` | `:115-142`, `:146-157` |
| Only a loop's own labels escape a macro's hygiene | `:376-388` |
| A local's declared type is evaluated again at each assignment | `desugaring.jl:1601-1614` |

**What still differs in behaviour.** Verne follows the JuliaLowering column.

| | JuliaLowering | flisp |
|---|---|---|
| Two macros of one statement (§4) | one world | each in the latest |
| `l(1) < l(2) < l(3)`: the order of the calls † | 1, 2, 3 | 2, 1, 3, as the manual's example still shows |
| `(x, y) = (1, g())` where `g` assigns `x`: `x` after it † | 1 | what `g` gave it |
| A bound with an effect, in a method with two defaults † | evaluated once | three times |
| `@eval f($(xs...), $y)`: when `xs` is iterated | in order | after `y` |
| Unescaped at top level in a macro: `x = 1; f = () -> (x += 1)` † | `x` is a local, and `f` works | a mangled global, and `f` throws |
| the same, `x += 1` with `x` a global of the macro's module † | `UndefVarError` | reads the global |
| `global a; a = 1` in a macro (#939, §10) | an error | works |
| `f(a) = (global a = 1; a)`; `f((x, x)) = x`; `[f(_) for _ in r if c(_)]`; `for f() in r` † | errors | accepted |
| An inner method's `where {U<:T}` with the outer method's `T` † | works | `T` isn't defined |
| `a, b, c = 1, 2` † | a syntax error | a `BoundsError` when it runs |

The rest is text and shape: messages, generated names (`#f#kw_body#1`), macro frames in stack traces, and the globals
that flisp leaves for each docstring.

**Does Base depend on any of it?** [probes/lower_base.jl](probes/lower_base.jl) lowers every statement of Base's files
with both and evaluates none: 283 files and 20,733 statements, with `Compiler`, `JuliaSyntax`, `JuliaLowering` and the
bodies of 158 `@eval` loops.

- **No statement fails under one lowerer alone.** Their warnings, their counts of methods and the globals they define
  are the same, and so are the two that box a captured variable (`Base.jl:232`, `logging/logging.jl:569`).
- **The order of the calls** differs in nine bodies ([lower_base_order.py](lower_base_order.py)): chained comparisons
  such as `first(region) <= first(span) <= last(region)` (`strings/annotated_io.jl`), and one `@eval` that splats
  (`multidimensional.jl:722`). None of these calls has an effect that the order could show.
- **Not compared in full:** 40 statements whose method bodies flisp builds when they run (`pair.jl:44`), 24 whose
  expansion is a `toplevel` (`@enum`, `@deprecate`), and two blocks that can't run outside a build of Base
  (`sysimg.jl:67`, `Base.jl:369`).

**Limit:** in the finished image, not during bootstrap. So this says nothing on macro worlds, which is §5's subject.

## 10. Three bugs of 1.14's lowering, and what a staged top level does with them (research phase)

**#939, a macro that declares a global and assigns to it** ([probes/macro_global.jl](probes/macro_global.jl)). It is
wider than the issue says. `quote; global a; a = 1; end` is rejected in a function, **at top level** and in a
top-level `let`, and from another module's macro.

| The macro returns | rc1, and the build with twelve fixes | rc1 under flisp, and 1.13.5 |
|---|---|---|
| `global a; a = 1`, used in a function, at top level or in a `let` | ``syntax: unhygienic global name `a` conflicts with an existing local variable`` | `a` is 1 |
| `global a = 1`; the first escaped; `global a; a + 1` | works | works |
| `global b; b = 1`, from module `Lib`'s macro, used in `Main` | the same error | `Lib.b` is set, and `Main.b` isn't |
| `global c = 1`, from `Lib`'s macro, used in `Main` | `Main.c` is set | the same |

- **Cause.** `relayer_global_if_unhygienic` moves the declared name to the caller's layer, to copy flisp
  (`JuliaLowering/src/desugaring.jl:103-116`). Its comment says so and that "This is buggy (references in the same
  scope don't resolve to it …)". The assignment after it keeps the macro's layer, so it makes a new local of that
  layer, and the check on `relayered_global` finds the two and throws (`scope_analysis.jl:602-608`).
- **It is a question of scope and not of worlds.** It happens after expansion, in scope resolution, in one statement.
- **The manual** says a macro's variable is local if it is assigned to "and not declared global"
  (`doc/src/manual/metaprogramming.md:825`).
- **Verne at `1bde1a2`, by reading.** It has no macros, and accepts the same code written by hand: `global a` puts `a
  ↦ declared` in the scope's frame (`lower/specs/Scopes.antt:56,198-207`), and the assignment finds it there
  (`open_assigned`, `:237-240`), and the binary prints 1. With names compared by bytes and layer, the macro's `global
  a` and `a = 1` have one layer and find each other in the same way.

- **Known upstream, though not as a report that was found.** Four of Julia's own tests used to check the answer and are
  `@test_broken` at the tag, with the comment "JuliaLowering rejects the unescaped `global`" (`test/core.jl:2876-2879`,
  `4795-4798`, `5229-5231`, `6517-6521`). In all four the macro and its use are in one module.

**#936, closures made in a loop**, and **#937, a labelled `break`** ([probes/boxes.jl](probes/boxes.jl),
[probes/label_break.jl](probes/label_break.jl)). Both are the analysis that decides whether a captured variable needs a
`Core.Box` (`JuliaLowering/src/binding_analysis.jl`). It runs after scope resolution, on binding ids, so neither
names nor layers nor worlds reach it. flisp on rc1 gives the same wrong answers.

The analysis shows in one more place: **element types**. `[y + x for y in Int[]]` is `Int64[]` if `x` isn't boxed, and
`Any[]` if it is.

| `x` | 1.13.5 | rc1 |
|---|---|---|
| assigned once | `Int64` | `Int64` |
| assigned again after the capture; assigned in both branches of an `if` | `Any` | `Any` |
| #936's shape: declared outside a loop, assigned and captured in it | `Any` | **`Int64`** |
