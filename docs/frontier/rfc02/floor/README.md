# The floor under Base

**Ran** rc1 on x86-64 from a fresh Core. [order.tsv](order.tsv) gives the smallest
working list I can justify for this path. Take the union through each checkpoint.

| Through | boot | essentials | int | float |
|---|---:|---:|---:|---:|
| Distinct names including inferences | 42 | 68 | 79 | 90 |

**Read** rc1 `src/init.c:595–620` and `src/toplevel.c:233–267,679–695`. Supply the initial
types, primitives, Core and Main, parsing, lowering, dispatch, worlds and control flow.
Module creation, export and public are evaluator operations. This explains the zero
primitive counts in exports and public. Boot includes optimized_generics at 1317.
Base_compiler resumes after each include. Its file total covers lines 1–333.
Only 15 names beyond boot are needed up to entry into coreio.

## Build these paths first

* **Ran** `jl_toplevel_eval_in` at `boot.jl:293` before Core.eval exists (615).
  **Read** `src/toplevel.c:830–864` falls back to native eval where the definition
  stops without a Julia hook (`Calls.antt:144–148`).
* **Ran** `jl_resolve_typegroup` at `boot.jl:412`. **Read** lines 396–415. Ordinary
  structs use type groups. Keep `_structtype` too for generated closures.
  **Ran** 43 foreign calls each to `jl_lower` and `jl_method_def`.
  **Read** `essentials.jl:1373–1519`. Default constructors generate lambdas.
  Definition table line 201 puts the expression first. rc1 takes the module
  first and uses flisp before Core._lower exists (`src/ast.c:1199–1227`).
  **Ran** `export foo` through both. The cold result is `:export`. With Base
  loaded it is a thunk (calls/bootstrap.out and runtime.out).
* [load.tsv](load.tsv) covers 38 builtins, 31 intrinsics and 21 ccall targets.
  **Guess** for synchronous output, stub only flush and the two ABI queries.
  Preserve progress bytes, paths, real type and binding identities and callbacks.
  Keep a logical stdout cell for the `cglobal` read. The sheet explains each choice.

## Where the implementations differ

**Read** line numbers refer to `definition/table.tsv`, `definition/src`,
`crates/verne/eval/builtins.tsv` and `crates/verne/eval/specs`. Eight C names
are absent from the definition table. `cglobal` has no implementation row.
`jl_lower` says prelude. Twelve names have main builtin keys. Other main links
are related IR paths. Dashes mean no match in that lookup.

* **Read** `Calls.antt:336–344` ignores using flags. `Define.antt:541–556`
  stops on a binding conflict where rc1 warns. Lines 181–188 need lowered
  method code. **Ran** three lambda expressions at the installer.
  **Read** `src/method.c:1367–1372` converts them. Main uses its own methods
  and Main globals (`EvalIr.antt:529–574`). Its ccall lowers to a global
  call (`docs/design/base-inventory.md:117–119`).
* **Ran** `_equiv_typedef` returns true for matching declarations with different
  field types (calls/types.out). **Read** `src/builtins.c:2780–2848` checks the
  name and ignores field types. `Define.antt:469–475,515–529` does the reverse.
  Type-group reuse only handles singletons (489–493). Main has separate reserve
  and fill steps (`EvalIr.antt:613–619,675–706`).
* **Ran** `fieldtype(Tuple{Int}, 2^32+1)` gives Int64. **Read** rc1 narrows to C int
  (`src/builtins.c:1346–1349`). `TypeRows.antt:424–473` keeps the full index and
  gives BoundsError here. Main refuses far indices (`Reflect.antt:246–259`)
  and limits getfield to tuples and Int64. Its float intrinsics specialize on
  Float64 and Int64 (`Builtins.antt:954–961,1026–1078`).
* **Ran** two zero-length Memory allocations compare identical. **Read**
  `src/genericmemory.c:55–66,92–93` shares the empty instance and charges an
  extra byte only for unions. `Memory.antt:35–41` calls new even at zero and
  charges that byte for every element in the allocation limit check.
* **Read** `definition/ARCHITECTURE.md:27` leaves resource stops to the host.
  The fieldtype depth guard signals missing coverage. Main distinguishes
  unsupported operations, 32-bit type handle limits (`Reflect.antt:45–57`),
  fuel exhaustion and stack overflow (`EvalIr.antt:274–278,796–816`).

## Read and repeat the count

**Ran** [counts.tsv](counts.tsv) per file and [floor.tsv](floor.tsv) per name.
Lower counts distinct names in printed thunks or installed bodies. Load includes
inferences, macro expansion, eval and calls into earlier files. Include work belongs
to the caller. Method only counts body references with no load evidence here.
Of 232 such file/name pairs, 65 have load evidence elsewhere. Check first_load
for use in earlier or later files. A skipped thunk branch
like `_equiv_typedef` at boot:258 need never run.

**Ran** GDB on the official Linux binary. All 29 file frames returned before
the expected “no compiler is available to write the image” failure. Counted
2,739 lower entries, 2,728 thunks and 2,697 method installations including
generated code. **Read** `src/toplevel.c:875–934` lowers each form. The IR pass
prints inputs to jl_eval_thunk and jl_method_def. Matching printed references
against names.jl can miss indirect names or misread quoted data.

**Ran** hit and min_hit with normal compilation and `--compile=min`. Locations
give the first enclosing file and line, sometimes none in eval. For foreign
entries count calls from anonymous JIT code. Exclude internal C helpers.
**Ran** 87 distinct names, including 19 of 21 ccall targets. **Guess** the other
two, jl_string_ptr and jl_symbol_name, compile to address arithmetic
(`src/ccall.cpp:2005–2026`). Stdout implies cglobal (`boot.jl:976`).
Inlining, tail calls and untraced non-Julia libraries could hide more.
The sets have no minimality proof. Errors cover the indicated checks and
examples. A compiled `Core._svec_len(())` trapped. The replay uses invokelatest.

**Ran** `nice -n 19 bun docs/frontier/rfc02/floor/check.ts --trace` from the
repository root with EVAL_WORK set to scratch space. Use `--logs` to reuse
traces or omit flags for examples and table checks. The replay matched 335
stdout lines. The sheet shows 323. It uses cold results for two names also
tested warm and omits two names outside the load set. All Julia runs use
`-O1 --startup-file=no --threads=1 -C x86-64`. The sheets use definition keys
(`egal` for `===`, `subtype` for `<:`, trailing `!` dropped). Sources refer to
rc1 src unless marked base. Definition links give table line/row. The loader
needs lowering from boot. The first explicit jl_lower ccall is in essentials.
