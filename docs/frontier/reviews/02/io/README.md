# iotoy: a total, proved machine that a partial driver runs, for RFC 02's IO half

A spike for the review of RFC 02. It tests the RFC's claim that Verne's IO can sit outside a total
machine: the machine's `step`, `run` (a fuel loop) and `resume` are `#![total]` and proved equal to their
spec, and only the driver ([driver/](driver/)) loops without a bound. A write is an event in the machine's
trace; a read stops it (`Blocked`), and the driver resumes it with the reply.

**Use it when:** you want a small, checked example of a total machine with a streaming, partial driver,
before changing Verne's own runner.

**Not for:** running Julia. Its five instructions (`Out`, `Inp`, `Dec`, `Jnz`, `Halt`) are a toy, not
Verne's IR.

## What it proves

- `specs/Lib.antt` states the machine (`move`, `go`, `resume`) and `feed`, the whole run as a function of
  the program and its replies.
- `proofs/Lib.antt`: `go-split` (running in chunks is running at once) and `go-grows` (a run only adds to
  the trace). Together they make streaming sound: a driver may stop after any number of moves and write
  only the trace's new part, in order.
- `step`, `run` and `resume` in `src/lib.rt` are proved to compute `move`, `go` and `resume`.

## How it is checked

`bazel build //docs/frontier/reviews/02/io:iotoy` proves it. `../plants-io.json` lists the bugs planted to
see the build refuse each claim, for `tools/python/plant.py`.

## Pitfalls

- `run` takes fuel and returns `Going` when the fuel runs out; that is the point, not a failure: the
  driver calls it again.
- The trace is a `Vec<u64>` that only grows. A driver that writes from it must keep its own count of what
  it has written, as the driver's `written` does.
