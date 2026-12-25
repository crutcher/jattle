# handlers_unproved: `try` on both evaluators, on code by hand

Lowering has no `try` yet, so this is how handlers are run (RFC 02): 120 programs as `CodeInfo` written by hand from what
Julia 1.14.0-rc1 lowers, in `main.rt` (B1's), `values.rt` (B4's) and `kinds.rt` (one of each exception).

## Running it

```sh
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved
bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved      # a line for each case; exits 0 if all are right
```

## How it is checked

- Each program runs on the recursion, on the machine, and on the machine paused after every move, and again with each small
  amount of fuel. All must end alike.
- What each writes is compared with what rc1 writes for the Julia program: [b1/julia](../julia), [b4/julia](../../b4/julia)
  and [exceptions.jl](../../../../rfc02/exceptions/exceptions.jl).
