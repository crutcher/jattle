# lower: lowering, from ast's Expr toward ir's CodeInfo

Lowering in JuliaLowering's order (#24, #102): desugaring to a small core, then scope resolution
(#334), then linearizing to [`ir`](../ir)'s `CodeInfo` (#335):
- `desugar(e)` gives [`ast`](../ast)'s `Expr` as the core tree that scope resolution reads, and
  `desugar_first(src)` parses a program and desugars its first statement, for tests and drivers;
- `scopes::resolve(known, core)` resolves one top-level expression as Julia 1.14 does in a file:
  its tree with each name bound (`Res`), each binding id's name, the names it warns about, and its
  first lowering error;
- `linearize::lower(names, res)` lowers a resolved expression to `ir`'s labelled linear form, which
  `ir::linear::renumber` makes `CodeInfo`; `lower_first(src)` does all four to a program's first
  statement, and `tree_run(src)` runs a program on `eval`'s tree evaluator, for tests and drivers
  that compare the two;
- `run::run_program(fuel, top)` runs a whole program through lowering, as Julia's `include` runs a
  file: each top-level statement in turn desugared, resolved with the globals that exist when it is
  reached, lowered, numbered and run by `eval_ir` (`run_one`), in the process the statements before
  it left. It ends (`Ended`) with the last value or the exception (recorded as `uncaught`), at a
  lowering error (`LoweringError(e)`, with scope resolution's `Error`, for its text, #418; `lower_stmt`
  gives the `CodeInfo` or the error), or out of fuel.

**Use it when** you need a program's meaning past its syntax: what declares and assigns which
names, where scope blocks are, and the code that runs it.

**Not for** the syntax tree's own shape (use `ast`), or for running code (use `eval`).

## The core tree

`Core` (`specs/Desugar.antt`) keeps `Expr`'s spine (a head applied to its arguments) for everything
that scopes don't care about. It adds forms for what they do care about:

| Form | From |
|---|---|
| `ref x` | a name read (`Expr`'s `sym`) |
| `quoted k` | a keyword argument's name, which isn't a variable |
| `assign x v` | `x = v`, and `x op= v` as `x = op(x, v)` |
| `decl_local x`, `decl_global x` | `local x` and `global x`; `local x = v` is a declaration then an assignment (`seq`) |
| `scope kind body` | a scope block: `while`'s body (neutral), an empty `let` (hard) |
| `let_in kind x v body` | `let x = v`: a hard block whose own local `x` (a `local-def`) starts as `v`, evaluated outside it; one block per binding, the first outermost. `let x` is a hard block declaring `local x`, as flisp makes it |
| `loop_for later it each`, `next_elem x` | `for`: whether it is a later spec of the same `for` (whose `break` leaves the whole of it), the iterator, and what each iteration runs. As flisp's `expand-for` nests it, each outer iteration is a neutral block that declares its variable, takes the element (`next_elem`), and holds the next loop; the innermost copies each outer variable first (a neutral `let_in` each), the last of them holding the loop's variable and the body |
| `the_elem` | `for (a, b) in xs` (#390): the iteration's element, as a value; the iteration declares the pattern's names as its own locals and destructures this into them |
| `next_outer x` | `for outer x` (#338): an enclosing scope's local `x` takes the iteration's element, so the iteration declares no `local x`, and a `for` of several specs doesn't copy it |
| `destructure p v` | `a, (b, c) = v` (#378): the pattern (a `tuple` head over names and patterns, `pat`), then the value; `local a, b = v` and `global a, b = v` declare each of the pattern's names (`pnames`) first. A left side that is no pattern (`t[1] = v`) stays `=` over its arguments |
| `bad` | what no parse gives |

`desugar` recurses over spines with fuel (`dsg n`), as `eval` does: each helper takes `dsg` one level
down, so that only `dsg` recurses, and the fuel (2^60) is more than any expression's size.

## Scope resolution

`specs/Scopes.antt`, following #334's survey, redone for Julia 1.14 (JuliaLowering's
`enter_scope!`, #366). A block's names are bound when it is entered (`open_block`), from what it
declares and assigns directly (`direct`; a nested block's are its own):
- its declarations first, in tree order: a `local` is a new local, a `global` a global, the same
  again nothing, and a `local` and a `global` of one name an error, worded by the later one's kind;
  a `let`'s or a `for` copy's variable is the block's first `local`;
- then each name it only assigns: at the top, a global; below, an existing local stays, and a global
  declared below the top scope stays; otherwise (no binding, or a top-scope global) it is a new local,
  which warns in a permeable block (neutral, with no hard block around it) when a global of that
  name exists.

A name read is its innermost binding, or a global. Binding ids are the order the locals were made.
A destructuring's names are assigned names of its block, in order, as an assignment's is; its
pattern resolves as a read would (`r_destructure`), since a write looks a name up as a read does. One
from a tuple literal of fewer elements than its pattern is Julia's syntax error (`short_tuple`), which
JuliaLowering finds while desugaring, before any scope, as it does a call's repeated keyword name
(`repeated_kw`, #397; desugaring makes such a call `kw_repeat`): `first_err` finds the first of them,
each node's own before its parts', left to right, so it comes before every scope error of its
statement (the difftest found the order). `for outer x` needs a local
`x` in an enclosing scope (Julia 1.14; `outer_missing` if not, a global too); Julia checks a block's
`outer` names as it enters the block, before its declarations (`check_outers`), which the difftest
found too, and looks past the iteration's own block, so a body that assigns `x` doesn't make it
one.

## Linearizing

`specs/Lower.antt` (#335), as JuliaLowering's `compile`: each form gives an operand that holds its
value and emits the statements that compute it. A slot or a Main global is read by a statement of
its own where it stands, so a call's arguments are read left to right; a call's callee is Base's
name; `&&`, `||`, comparison chains and `if` branch to labels, their values meeting in a slot of
their own past the bindings' (Julia's `@_n`); `while` jumps back to its condition, and `break` and
`continue` to the innermost loop's labels; a block's locals are made undefined as it is entered
(`NewvarNode`), and a `let`'s after its value is computed and before its variable takes it. A call with keyword arguments (#379) is lowered as Julia 1.14 lowers it: its arguments
sorted (`classify`: an inline keyword's value, a positional argument, a `;` block's values, a bare name
there its own); Julia's first pass (`prep`) evaluates, in source order, each that isn't a name or a
literal, positional or keyword; then the keyword values, inline then the blocks', their tuple (Julia's
`NamedTuple`), and `Core.kwcall(nt, f, positional...)`, the names and literals among the positional
arguments read there. `eval_ir` throws Julia's `MethodError` for it, as no builtin takes keywords.
`f(;)` is an ordinary call. Implicit multiplication (`2c`, `2(x + 1)`, #395) desugars to a call of `*`, as
Julia's `Expr` has it. What M5 doesn't lower (wide literals, #293; other heads) is `unreachable`, which `eval_ir` reports as unsupported. A tuple `(a, b)` is a call of `Core.tuple`,
and `t[i]` one of `Base.getindex` (#378), `t` evaluated first and once. In an index, `end` and `begin`
are `Base.lastindex` and `Base.firstindex` of `t`'s value, with the index's position for several
indices (`lastindex(t, k)`), as Julia's lowering gives them (#417): `Ctx.target`, which a nested
index replaces (`ref_node`, `indices`, `read_global`). The tree evaluator doesn't have them; the
generated programs it is compared on don't use them. A tuple with an assignment among its elements would be a
named tuple, which M5 doesn't have, so it is `unreachable` too. A destructuring (#378) is lowered as
Julia 1.14 lowers it: from a tuple literal of as many elements (and no assignment among them), each
element is evaluated, then each pattern assigned, and the value is `Core.tuple` of them, which is why
`(a, b) = (b, a)` swaps; otherwise the value is evaluated once, and each pattern takes
`Core.getfield(Base.indexed_iterate(x, i[, s]), 1)` in turn, the state `getfield(…, 2)` taken only
when another follows, and the value is its own. Julia's lowered code reads a global right side again
for each element; that is the same as reading it once, since only builtins run between, and when a
pattern assigns the right side's own name Julia copies it first (`t, b = t`). A `for` (#338) is lowered
as Julia 1.14 lowers it: the iterator evaluated once, `next = Base.iterate(it)` kept in a merge slot,
at the top `!(next === nothing)` or past the loop, the element and the state `Core.getfield(next, 1)`
and `getfield(next, 2)`, the variable taking the element (`take_slot`, `take_global`, from `Ctx`'s
`elem`), then the body, `continue`'s label, `next = iterate(it, state)`, and back to the top. In a
`for` of several specs, `break` leaves the whole of it and `continue` goes on with the latest spec,
as Julia's (`loop_for`'s `later`). Differences from Julia 1.14's statements,
kept until the values exist (#368): the callee is `Base`'s name where Julia reads `Main.:+` and calls
it (M7), and a global is assigned directly where Julia has `declare_global` and `convert` (M6).

## Resolved code as a tree (`specs/Reval.antt`, #336)

`reval` runs resolved code (`Res`) as a tree: the semantics that `lower`'s code refines, against which #336's
refinement theorem is proved one pass at a time. Linearizing is proved against `reval`, and the front
passes relate `reval` to the tree evaluator. It makes each of `lower`'s choices, in its order:
- arguments are evaluated left to right;
- `&&`, `||`, chains and `if` decide on a `Bool`, and any other value is a `TypeError`;
- `end` and `begin` in an index are the indexed value's `lastindex` and `firstindex`;
- what `lower` leaves `unreachable` throws `Unsupported`.

A node ends as a `Flow`: a value, an exception, `break`, `continue`, `return`, or out of fuel. Keyword
calls, `for` and destructuring aren't in it yet; they throw `Unsupported`.

Its executable twin, `reval::reval` (`src/reval.rt`, #434), is proved equal to the spec. The property
`reval_agrees_with_lowered_code` difftests the spec itself: on 3000 generated programs, `reval` of the
resolved tree gives what `eval_ir` gives on the lowered code (the outcome, the globals and every event).
It skips a run out of fuel on either side, and `reval`'s `Unsupported` (its forms not yet in it). The
property found that gap first: a keyword call.

### The refinement theorem's node lemmas (`proofs/Refine.antt`, #336)

Each `cmp` case's code, walked from its first statement (`walk`, from eval's lemmas), does what `reval`
does with the node. The statement is on #336; `Sim` is its general conclusion (some steps reach the node's end with its operand reading `reval`'s value, the values stored before the node kept (`Keeps`), or end the run with its exception; the process is `reval`'s). So far: `literal-node` (no code for a value; `unreachable` for a wide integer, `unreachable-walks`) and `global-node`, a global read outside an index. Composition: a node's lemma for every build and state is `NodeSim` (`cmp` only appends, `Extends`, and `Sim`); an operand's read is `Stable` (it reads alike in any later machine that `Keeps` the values below it); `values-sim` composes a call's arguments, given each node's lemma, into `VSim` (each operand reading its value, or the first exception ending the run). `call-sim` is the first compound node: a builtin's call without keywords, its arguments' code (`values-sim`, each argument's `NodeSim` given, `Each`) then the call statement (`call-walks`, the arguments read by `reads-all`), does what `call_r` does; `values-stops` says `values_r` stops only on a flow that isn't a value. `call-node` lifts it to the tree: an application whose spine is a `Call` head over a builtin's name has its `NodeSim`, given its arguments'. The machines are related by `Agree`: the same process, and each local's slot holding what `reval`'s local does. `slot-node`, a local's read (its slot holding `reval`'s value, or both undefined, the `UndefVarError` naming the binding as the code's slot names do), is the first node that reads it. `set-slot-node`, an assignment to a local, the first that writes it: the value's code, then the assignment (`assign-walks`), stores the value in the slot as `reval` stores it in the local (`Agree` also holds that the frame has a slot for each local). `set-global-node`, an assignment to a global (`assign-global-walks`): both decide on the same binding's kind, so the global is set in both, or both throw `Unsupported`. `seq-node`, a sequence: the first's code, then the second's, the walks joined. `block-node`, a block: its `newvar`s (`newvars-sim`, each slot made undefined as `reval`'s `undefine` makes the local; `newvar-walks`, `newvars-extends`), then its body. `init-plain-node` and `init-block-node`, a local given a value before its body (a `let`'s, with a block for its body): the value's code, the block's `newvar`s if any, the assignment, then the body, in `reval`'s order (`cmp-init-other` is `cmp`'s clause for a body that isn't a block). For the branching nodes: `Extends` also says the label counter only grows; `gotoifnot-walks` (on `true` the next statement, on `false` the one after the label, a `TypeError` on any other value) and `goto-walks` follow a jump to a label through `ordered-labels`. For the merge slots: `Extends` also says `extra` (the merge slots' counter) only grows, `Sim`'s value case keeps the frame's slots' count, and `proofs/RevalLen.antt`'s `reval-len` says `reval` keeps the number of locals (each helper, given that its `go` does, then by induction on the fuel). `NodeSim` takes `Room` (the locals fit in the context's bindings, and the frame holds every merge slot up to the build's `extra`), and each node passes it to its parts at their machines and states (`room-at`). It also takes `InRange` (the code's `labels` is at least the build's, and below `top`, so a label a node makes is in range and no label count saturates), passed to the parts with `in-range-at`. `Extends`' counters claim growth only when the later count is below `top` (`sat_add` saturates), which every run's `Room` and `InRange` give. `Simulates c code run` is `NodeSim` with the code and the run abstracted (`NodeSim` is `cmp`'s and `reval`'s instance), so an arm with no code is one too (`literal-sim`). `&&`, `||` and `if` all lower as a `diamond`: the condition's code and the branch (`gotoifnot-walks`), the first arm's code, its value into the merge slot and the jump to the end (`goto-walks`), the second arm's code and its value into the merge slot, and the slot's read (`merge-read`). `diamond-sim` proves it does what `reval`'s two-armed branch does (a non-`Bool` condition ends with its `TypeError`); the merge slot's place past the locals keeps `Agree` (`agree-past`). `and-node`, `or-node`, `if-node` and `if-else-node` are its instances, through `diamond-node`. `walk-then` joins two walks; `sim-then` puts a walk that keeps the values before a part's `Sim` (the sequence, block and `init` nodes end with it); `call-step` is a call on operands that read their values (of a `Callable` builtin: a global of Base, or of Core other than `kwcall`) (`call-sim`'s last step, and a comparison's); `stable-later` carries an operand's stability to a later machine. For comparison chains: `op-sim` (a comparison's call: a builtin's, or `Unsupported` for another operator; `op-extends`, `op-len`), and `links-sim`, by induction on the links: each link branches to the chain's `false` label unless the comparison before holds, then runs its operand's code and its comparison. Its conclusion, `LSim`, is `Sim` with one more way out, an early exit with `false` at the statement after that label (`lsim-then` puts a walk before it). It takes `Links`, which a lone operator fails: the parser never makes one, and `links` and `links_r` differ on it. `chain-node`: the first two operands' code and their comparison (each step joined by `sim-then`), the links, then the merge: the last comparison's value into the merge slot and the jump to the end, or `false` into it at the `false` label; then the slot's read. `Sim` takes the context's loops' labels, and covers the jumps: on `break` and `continue` the walk reaches the innermost loop's exit or top label (`Jumped`: the state agreeing, the values kept), and on `return` the run ends with the value. `VSim`'s and `LSim`'s other flows are `Sim`'s, so every node passes a part's jump on (`sim-then` and `jumped-then` after a prefix). `jump-node` (`break`, `continue`; `InLoop`: the lowering is in a loop just when `reval` is), `return-node` and `return-bare-node` (`goto-at`, `ret-walks`). `while-node`: `while_node`'s code (the condition at the loop's top label, a branch to the exit, the body in `loop_ctx`, a jump back to the top) does what `while_r` does, by induction on the iterations' fuel (`while-run`): the condition's `false` exits with `nothing`, the body's value or `continue` goes back to the top, its `break` to the exit. `node-via`: a node whose `cmp` and `reval` clauses are some code and run does what that code's `Simulates` says; `diamond-node`, `call-node` (through `vcall-sim`, the arguments' values then the call), `tuple-node` (`Core.tuple`) and `unsup-node` (any node both take for `Unsupported`) are its uses. `Simulates` (whose body at one build is `SimAt`) takes `reval`'s context too, and `CtxAgree`: the lowering's target (the indexed value's operand, for `end` and `begin`, #417) reads `reval`'s, stably, the index's place agrees, and the locals are named alike (`Named`); each node passes it to its parts at their starts (`ctx-later`). `Room` says `reval`'s locals are the context's bindings. `global-any-node`: a global read under any target, `end` and `begin` inside an index being the target's `lastindex` and `firstindex` (`index-end-run`), and any other name the global's value (`global-read-run`). `ref-node`: `x[i, ...]`, `x`'s code, then the indices (`indices-sim`, as `values-sim` but each in its place into `x`'s value, whose `Tgt` is `x`'s operand), then `Base.getindex`; `ref-empty-node`, a bare `Ref`. `then-sim`: two parts in a row (`seq-node` is its instance). `seq-list-sim` and `seq-head-node`: a `Block`'s or the top level's statements; `slot-any-node`, a local's read as a node; `void-node`. Each node kind's lemma is also stated as a `Simulates` of its own clause (`X_node` against `X_r`): `chain-sim`, `return-sim`, `return-bare-sim`, `while-sim`, `ref-sim`, `jump-sim`, besides `diamond-sim`, `vcall-sim` and `seq-list-sim`; the `*-node` lemmas are `node-via` over them, given a spine with the head. So the final induction can dispatch on `node`'s tests without knowing the head itself. **`pass-refines`**, by induction on the fuel: for every tree that `Supp` covers, in contexts that agree on the loop (`InLoop`), `cmp`'s code does what `reval` does, at the same fuel (`NodeSim n n`). `Supp` mirrors `cmp`'s clauses and `node`'s tests (`SuppNode`); it leaves out destructuring, `for` and keyword arguments, which `reval` doesn't run yet (#436), and covers every shape both take for `Unsupported`. `main-node` dispatches on `node`'s `same_head` tests (`cond-true`, `cond-false` carry the coverage), each kind's lemma at every argument shape (`call-any` ... `ref-any`), through `sim-eq` and `unsup-eq`. **`lower-refines`**, the pass's theorem: a covered top-level statement, lowered and renumbered, run by `eval_ir` from a fresh frame in process `p`, does what `reval` does from the state with every local undefined (`Refines`: with enough fuel, `reval`'s value, or its exception, with its process). Its premises are sizes only (statements, labels and slots within `top`); that the code is `ordered` (`numbered` without the uses' check, which no proof relies on) is proved (#467, `ordered-of`): `Extends` says each node keeps the temporaries in order (`TempsOK`) and places its labels once, within its range of the label counter (`Fresh` of `placed`); parts in a row compose by `ext-trans` and `ext-emit`, and the nodes that place their own labels after their parts (`diamond`, chains, `while`) by `fresh-app` and `fresh-join`.
With `reval`'s value, the walk reaches the next statement, and the node's operand reads that value
(`temp-reads`). With `reval`'s exception, the walk ends with it. `global-walks` is the statement's step.

## Running programs

`specs/Run.antt` (#335, layer 3). A program's statements are its top-level expression's arguments,
with a `toplevel` among them flattened (`flat`): JuliaSyntax gives `a; b` on one line of a file as a
`toplevel` inside the file's, and `include` runs each of its arguments as a statement of its own, so
`y = 2; local y = y` lowers its second statement knowing `y` is a global. Each statement has `fuel`
steps of its own. The globals a statement's scopes know are the process's assigned ones (`names`), so an
assignment in one statement makes a global the next ones see. Only assigned globals count, as Julia
1.14 tests `binding_kind(m, x) === PARTITION_KIND_GLOBAL` (JuliaLowering's
`is_defined_and_owned_global`, rechecked for #336): a declared-only global, a constant and an import
don't, so assigning one in a soft scope makes a local, with no warning. M5 makes assigned globals
only; M6's `const` and later kinds meet this rule.

## How it is checked

- **Proofs:** `desugar` and `scopes::resolve` are proved equal to their specs. Its functions recurse mutually, measured
  by (64 × level + rank) × 2^64 plus a list's length (`proofs/Invariants.antt`). The pops are proved
  in `proofs/Desugar.antt`, with `facts`' `pop-rev`. Eight planted bugs were refused: a hard `while`,
  a neutral `let`, no copy of an outer `for` variable, `local` and `global` swapped, `+=`'s operator
  kept with its `=`, `let` dropped, a keyword argument's name as a variable, and an empty `let` with no
  block.
- **Linearizing:** proved equal to `specs/Lower.antt`, with `ir`'s `pop` read through `popped` and
  `snoc-rev` in the tactic; its measures are desugar's (`proofs/Invariants.antt`). Six planted bugs
  were refused (a branch's join before its `false`, a loop jumping to its exit, `break` and
  `continue` swapped, a slot unnumbered, a chain's operands swapped, merge slots colliding).
- **Tuples** (#378): `tuple_node`, `ref_node` and `has_assign` are proved equal to the spec
  (`proofs/Tuples.antt`: `has_assign-reverse`, since the code reads the elements latest first; and
  `cmp`'s build split by the kind of expression, which the tactic stopped proving at once when
  `node` grew). Five planted bugs were refused (`Base.tuple` for `Core.tuple`, a global's assignment
  missed in a tuple, `getfield` for `getindex`, `Core` callees not resolved, and a false `cmp-head`).
  `src/lower_tests.rt`'s `lowers_tuples_and_indexing` runs tuples, nesting, printing, `BoundsError`,
  `==` and a named tuple.
- **Lowering destructuring** (#378): `unpack`, `unpack_args` (with `iterate_op` and `field_op`),
  `assign_each`, `refold` and `destructure_node` are proved equal to the spec (`proofs/Tuples.antt`:
  `refold-rspine`, a spine put back together is its tree; `destructure-fast` and
  `destructure-whole`, the two paths). Five planted bugs were refused (the element's `getfield` at
  2, the position not advanced, the values assigned from the second, a global target in `Base`,
  and a false `refold-rspine`), and a sixth (the fast path for a longer literal) where the answer
  reads its condition. `lowers_destructuring` runs the swap, side effects' order, nesting,
  `BoundsError` and `local`; 18 hand-picked programs agree with Julia.
- **Which statement stopped a run** (#360): `run::run_program_at` runs a program as `run_program`
  does and also gives the number of the top-level child whose statement stopped it (`a; b` on one
  line is one child), for `julia FILE`'s `in expression starting at FILE:LINE`; `lemmas/RunAt.antt`
  proves its ending and process `run_program`'s (`run_program_at-run`, exported for the CLI). Three planted bugs were
  refused (a stop numbered 0, the count from 0, a false `flat-parts`); a test checks four programs.
- **`&x`** (#405): desugaring makes it `invalid`, and `first_err` reports it ahead of every other
  syntax error of its statement, as JuliaLowering does; a call whose keyword names repeat is marked
  but kept, so an `&` in it is still found. Four planted bugs were refused. 15 hand-picked programs
  agree with Julia 1.14 as runs and as scope errors, and `m5run` makes `print(&x)` now and then.
- **Repeated keyword names** (#397): `entry_name`, `entries_from`, `kw_name_of`, `arg_names`,
  `names_from`, `mem`, `has_dup`, `by_head` and `first_err` are proved equal to the spec
  (`proofs/Names.antt`); seven planted bugs were refused (the first name's check dropped, `same`
  negated, a bare entry's name dropped, the walk stuck on one argument, the check on tuples, the
  parts checked right to left, the error misnamed). 20 hand-picked programs agree with Julia 1.14
  both as runs and as scope errors (JuliaLowering's order against short tuples, `for outer` and
  conflicts), and `m5run` repeats a keyword name now and then.
- **Implicit multiplication** (#395): `by_head` is proved equal to the spec; three planted bugs were
  refused (`+` for `*`, the case skipped, the callee without its `call` head). 12 hand-picked
  programs agree with Julia 1.14, and `m5run` generates `2x` and `3(…)`.
- **Keyword arguments** (#379): `kw_split`, `sort_arg`, `classify`, `any_kw`, `pos_of`,
  `first_pass`, `prep`, `arg_ops`, `kw_node` and `call_node` are proved equal to the spec
  (`proofs/Kwargs.antt`); eight planted bugs were refused (in eval: the tuple not read, the error's
  condition flipped, `kwcall` misspelled; here: a global not simple, a keyword value pushed before the
  later ones', the blocks' values before the inline ones, a block taken for an argument, an empty
  block taken for a keyword). 23 hand-picked programs agree with Julia 1.14, the order-sensitive ones
  among them (an undefined name read after a keyword value prints), and so do 60,042 generated
  cases; the tree evaluator's `kwcall` (#307) orders the arguments the same way, and the property
  `lowering_agrees_with_the_tree_evaluator` now makes some keyword calls.
- **A pattern loop variable** (#390): `for (a, b) in xs` (`spec_pat`, `spec_names`, `takes_of`,
  `the_elem`) is proved equal to the spec; seven planted bugs were refused (a pattern dropped, its
  names declared global, a later spec not copying them, the element resolved to nothing, and three in
  `ast::copy_expr`). 13 hand-picked programs agree with Julia 1.14 (nested patterns, `(a,)`, an
  element too short or not iterable, a pattern spec before or after another), and both generators
  make some.
- **`for outer`** (#338): desugaring (`spec_outer`, `takes_of`) and its resolution (`outers`,
  `check_outers`, `next_outer`) are proved equal to the spec; four planted bugs were refused (the
  iteration's own block searched, a global taken for a local, the element taken by a new local, the
  check made after the block's declarations). 9 hand-picked programs agree with Julia 1.14, and both
  difftest generators make some `outer`; the two differences they found are regressions.
- **Lowering `for`** (#338): `for_node`, `take_slot` and `take_global` are proved equal to the spec,
  and `later` through desugaring and scopes. Six planted bugs were refused (several specs' `break`
  leaving only the inner one, the element as the state, `continue` with no label, the variable's
  slot off by one, every spec but the first not `later`, the next state in another slot).
  `lowers_for` runs ranges, tuples, a number, `nothing`, `break` and `continue` with one and with
  two specs, and the variable reassigned. The difftest found that several specs' `break` leaves
  the whole `for`.
- **Running programs:** `run::run_program` and its parts are proved equal to `specs/Run.antt`
  (`proofs/Run.antt`), with lemmas that name `lower_stmt`'s and `run_one`'s results so that `grind`
  doesn't unfold them. Twelve planted bugs were refused, among them running out of fuel reported as
  a lowering error or as going on, the `uncaught` event replaced, the last value not updated, the
  lowering error's check inverted, the globals' names reversed, a statement's arguments dropped, a
  `block` flattened as a `toplevel`, and false conclusions in two lemmas.
- **Lowering end to end** (`src/lower_tests.rt`, with `expect` and `check`): programs lowered,
  well formed and run by `eval_ir` (calls and globals, `&&`, `||`, chains, `if`, `elseif`, `?:`,
  `let`, `while` with `break` and `continue`, Julia's soft scope in a file, `UndefVarError`s); and the
  property `lowers_as_evaluated`: on 2,000 generated M4 programs, `eval_ir ∘ lower` gives the tree
  evaluator's outcome and every byte it prints, on well-formed code (#336). A bug planted in both the
  spec and the code, which the proofs then accept, was caught and shrunk to `(true || 0)`.
- **Destructuring** (#378): desugaring (`pat`, `tup`, `pnames`, `decl_all`, and `eq_of`'s and
  `decl1`'s new cases, with `eq_of-other` in `proofs/Desugar.antt`) and scope resolution are proved
  equal to the spec. Six planted bugs were refused (a pattern taken on either part, the names in
  reverse, the pattern and the value swapped, the names not assigned, `local` declared `global`,
  and a false `eq_of-other`). The scopes difftest's `scopetle` destructures (plain, nested, after
  `local` and `global`).
- **Tests:** `src/tests.rt` parses programs (through `desugar_first`, outside `#[cfg(test)]` so that
  its proof can be answered) and checks their cores, written as S-expressions and compared with
  `expect`: compound assignment (and `global x += 1`), `let`'s
  blocks (with and without values, and with none), `for`'s copies, declarations, `while`, and a
  keyword argument.
- **Scope resolution, planted bugs:** seventeen were refused, among them E1 and E2 swapped, the
  warning without its lookup, the top scope's assignments as declared globals, a neutral block's
  hardness forgotten, the top scope's globals counted, the environment not restored, `local-def`s
  found before `local`s, and globals checked from the first.
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `lower` runs
  [`driver`](driver) on one top-level expression with some of `x`, `y`, `z`, `i` already globals
  (`scopetle`: assignments, `+=`, reads, `local` and `global` with and without values, `let`, `for`
  with one or two specs, `while false`, `if`, `begin`, nested), and compares its locals, warnings and
  error with Julia's ([`tools/difftest/lower.jl`](../../tools/difftest/lower.jl)): the locals from
  `Meta.lower`'s slots (a `#k#x` rename counts as `x`), the warnings and the error from
  `include_string` in a module with those globals. 12,000 cases over three seeds agree (and 45,000 more,
  both ops, once it destructured); about 2% warn,
  2% are E1 and 0.6% E2. Warnings are compared sorted: their order is #340's.

  `lower`'s `run` (`m5run`) runs whole programs through `run::run_program` and through Julia's
  `include_string`, and compares the outcome and every byte printed: several statements, some on
  one line with `;`, of assignments, `+=`, `local` and `global`, `let`, `if`/`elseif`, `while` with a
  counter and `break`/`continue`, `&&`, `||`, comparisons, and calls of `println` and arithmetic.
  Its `print` and `println` take keyword arguments now and then (#379: inline, in parentheses or
  not, and after a `;`, a bare name there too; distinct names). It destructures (#378: distinct names, nested, after `local` or `global`, from a
  tuple literal of at least as many elements, from `tt` or from a scalar; 1,572 of 5,000 programs do).
  It runs `for` (#338) over short ranges, tuple literals, `tt` and scalars, with one or two specs.
  Tuples (#378) are held only in `tt`,
  with scalar elements, and meet indexing (`Int64` and `Bool` positions, in and out of range),
  `length`, `==`, `!=`, `===` and printing (nested there): Julia orders tuples with `<`, which M5
  doesn't. 60,000 cases over three seeds agree, with destructuring too; it found that a line's `;`
  statements are top-level statements each.

## Pitfalls

- **flisp's block structure decides counts, not just bindings.** A `for` with two specs copies the
  outer variable into the innermost iteration's block, which also holds the loop's variable; a
  `local-def` and a `local` of one name are two locals. The difftest found each; read
  `expand-let`, `expand-for` and `resolve-scopes` before changing the core tree.

- **`a; b` on one line of a file is a `toplevel` inside the file's,** and Julia runs each of its
  statements on its own, so the second lowers knowing the globals the first made. Running it as one
  statement gave `y = 2; local y = y` the wrong scopes; the difftest found it.

- **`local a, b = 1` is a tuple's destructuring,** `local (a, b) = 1`, not two declarations. A test
  assumed otherwise.
