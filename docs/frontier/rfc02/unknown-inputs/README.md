# From lowered Julia to a checked computation

Start with a Julia method and input types. The values are unknown. The definition
of Julia in [../definition](../definition) runs up to a test, a heap operation or
a loop head. `flatten.ts` asks AnTT for these stops, follows the branches and
writes a function on words and lists. Its proof replays the definition. A mistake
in a jump, heap update or move count has to survive that check.

## Run it

Use Bun, Julia 1.14.0-rc1, AnTT and the Bazel toolchain of this checkout.
Set `EVAL_WORK` to an existing scratch directory. Set `RATTLE` to the Rattle
checkout if it is outside the usual sibling directory. `ANTT` and `JULIA` can
name the two executables. Run here, one generation at a time.

```sh
nice -n 19 bun flatten.ts --build s
nice -n 19 bun flatten.ts --build 'reverse!'
nice -n 19 bun flatten.ts --all
nice -n 19 ./antt.sh check --no-cache -j 2 --process-memory 4GiB src
```

The first command exports the image, derives the sum, checks the whole library
and rebuilds [the Rattle crate](../plain-rattle). The second exports and checks
a heap function. It reports why there is no compiled result. `--all` rebuilds
every example except the explicit refusal probe `push!`. It starts in scratch
space without the selected images or generated AnTT modules. It checks the
library with the cache off, runs the Base comparison, installs the outputs and
regenerates, compares and builds the Rattle sources. It restores the old files
on a failed check. Set `TRACE=1` for diagnostics.

For a quicker edit, set up the local project with `./antt.sh --version` and run
`bun flatten.ts s` or `bun flatten.ts countdown Countdown --image OtherImage --source other.jl`.
This uses an existing image registered in `src/Lib.antt`. Add `--line N` if the
function has several bodies in that file. This mode checks just the output module.

## Add a function

Copy [base/reverse.jl](base/reverse.jl) to a new file in `base/`. Start the
filename with a lowercase letter and use lowercase letters, digits and single
underscores between words. Define the function there or call one in Base. Small numbered
`t001()` probes with scalar answers collect the methods needed on each path.
Include error paths and paths possible at an arbitrary loop head. The theorem
starts at the selected function, with no restriction to the probes' values.

In the Julia comment headed `#= flatten`, put a single JSON line giving
`function`, `types` (`Int` or `Vector{Int}`) and a fresh capitalized `module`.
The types specialize untyped arguments and check the selected signature.
The module names `Lib`, `Fuel` and `Return` are reserved.
For Base add the recorded source basename and method line. For the reverse
wrapper, `loopLine` selects the inner method. For a supported word function set
`"compile":true`. Finish the block with `=#` on its own line. Run
`bun flatten.ts --build NAME`. The filename supplies the image name.

An optional AnTT invariant follows the JSON line. First omit it to see the
arguments of `fromN` at each loop head N. The generator includes it in the
checked module. For reverse the two ends have equal length and reversing the
middle finishes the job. [Reversal](src/Reversal.antt) proves this by induction
with [Exchange](src/Exchange.antt), then applies the generated theorem to the
one-argument call. The invariant alone does not prove the induction.

## Which theorem to use

* `plain f` spends one fuel per loop head. `none` means the fuel ran out.
  `measured` takes a successful result to the caller's observation after exactly
  `moves f` quiet moves. `computed` hides the count. An arbitrary receiving frame
  gets the result through Julia's own return operation.
* For pure words, `tracks k` relates the top-level call to `plain k` in both
  directions. A return by move k needs at most k fuel. See [Return](src/Return.antt).
  Heap changes and exceptions have a forward theorem with a separate `Post`.
* For an explicit callee or statement cut, [prefix.ts](prefix.ts) writes
  `path_*` lemmas with the required callee returns or continuation as premises.
  They count the intervening moves. They supply no unconditional result or fuel
  bound for the omitted code. [Caller.twice_is](src/Caller.antt) uses the
  sum theorem twice for `0 ≤ n < 2^63`. The [Base](base/README.md) theorems
  for `gcd` and `lcm` cover every pair of 64-bit words.

The handwritten clients keep their earlier statements. Some generated
steps have moved inside larger proofs. For example, the 24-move branch
formerly called `S.l3_path_st` is now two steps of 7 and 17 moves inside
[`S.path3`](src/S.antt). Use `measured` for the whole call.

## What the caller sees

* [programs.jl](programs.jl) has branches, loops, a Ref, a mutable field and
  vectors. [WordSums](src/WordSums.antt), [Plus](src/Plus.antt) and
  [Fills](src/Fills.antt) supply fuel and mathematical results under their
  stated size bounds.
* [extras.jl](extras.jl) uses two allocations and a two-field object. A
  [history](src/History.antt) records births and edits, newest first. Replay
  uses the caller's maker and heap; a new object has a name and no address. [Rounds](src/Rounds.antt) accounts
  for every object of the descending loop, including those no longer reachable
  from local variables. The existing single field carried around a loop keeps
  its explicit location and lookup theorem.
* A vector has a header, a zero-offset Memory, contents and spare cells.
  [Both](src/Both.antt) allows either identical descriptors or separate storage.
  Writing through either argument preserves the spare cells and all other
  lookups. [Examples](src/Examples.antt) includes aliasing, short vectors and
  a partially written destination. A bounds error or a thrown word stops
  immediately before unwinding. The caller may have a handler.

These statements concern quiet execution in the exported image at its final
world. Lowering and export are outside the proof. The examples establish
results for selected methods, with no coverage claim for Base as a whole.
There is no general solver for fuel, dispatch, exceptions or allocation.
Local histories handle up to two fresh objects with initialized word fields
between loop heads. Those references cannot cross a back edge. Caller objects
are one single-word box or up to two vectors. Overlapping windows, changing
capacity and general object graphs are outside this representation.
