# Who put zero in the parcel?

A shipment fails in Julia's `div`. Open the recording and try three commands.
Here are selected lines from the [terminal](sessions/parcel.txt).

```text
Move 35552/35552  uncaught DivideError
> #0 div  int.jl:359  pc 2
    x = 120   y = 0   T = Int64
  #1 dispatch  parcel.jl:15  pc 5
reopen> up
    parcel = Shipment(ledger=Ledger@0.2)   pieces = 0
     14      pieces = parcel.ledger.counts[3]
  >  15      div(120, pieces)
reopen> who parcel.ledger.counts[3]
parcel.ledger.counts[3] = 0  stored in move 482
    book = Ledger@0.2(counts=[5, 9, 12]@0.1)   stock = 12   orders = 12   remaining = 0
  >  10      book.counts[3] = remaining
reopen> who remaining
remaining = 0  assigned in move 417
  >   9      remaining = stock - orders
```

The count was 12. Both names reach the same ledger. The reservation took
all 12, and dispatch later used the remaining count as a divisor.

## Record and reopen

Both machines need Linux, Bun, this checkout and [Rattle with AnTT](../evaluator/README.md#what-it-needs).
Only the recorder needs Julia 1.14.0-rc1. From the repository root use a fresh filename.

```sh
R=docs/frontier/rfc02/reopen
nice -n 19 bazel build //docs/frontier/rfc02/evaluator:evaluator_unproved
nice -n 19 bun "$R/record.ts" "$R/examples/parcel.jl" --out parcel.crash
nice -n 19 bun "$R/reopen.ts" parcel.crash
```

Send only the file. **Trust the sender and review for private data.** It contains
source, Base excerpts, the image, input, replies, checkpoints and ending.
Checksums detect damage. They cannot authenticate the sender.

* `goto N` shows the state after N moves. Zero is boot. `back` and `next`
  seek a different running line. Add `call` for a task or depth change,
  `move` for one step. `up` selects a caller, `down` a callee. Try `log` or `help`.
* `print book.counts[3]` uses raw fields and one-based linear indices.
  Use `@3` for slot 3 if names repeat. `who` stops **before** the write.
  Immutable fields belong to their containing slot or cell. Arguments lead to
  the call. For a store in Base the selected caller shows the user assignment.
  For `unsafe_wrap`, inspection follows aligned cells of the same element type.
  It reports unavailable storage for views that reinterpret bytes.
* `record.ts FILE.jl` saves `FILE.jl.crash` on uncaught exceptions.
  Use `--always` for other endings, `--stride N` for checkpoint spacing
  (4,096), `--limit N` for the move budget (20 million). Refusals and limits exit 2.

**Scope.** This runs the single-threaded definition with a fixed seed and
[simulated host](../evaluator/theorem/Claim.antt). Export executes trusted code
repeatedly. Give definitions followed by a script body (`--line N` sets its start).
The body becomes a local scope in `t000()`. Reserve names like `t001` and `x001`.
For `--stdin FILE`, consume the whole input per pass. Export sees repeated
copies, so EOF can differ. Some methods, slots and lines may be missing.

**Checks.** `reopen.ts FILE --verify` compares all checkpoints from boot.
Ordinary replay checks both ends of each visited span. Neither check validates
the displayed values or the write observations used by `who`.
`bun "$R/play.ts" --keep DIR` records and compares [four sessions](sessions)
and tests equal writes and [wrapped arrays](examples/wrapped.jl).
Replay with `--from DIR` without Julia.
`bun "$R/prove.ts" DIR/parcel.crash 481` checks a whole state before any host replies.
Pass a recording of [long.jl](examples/long.jl) to `bun "$R/bench.ts"` for timings.
