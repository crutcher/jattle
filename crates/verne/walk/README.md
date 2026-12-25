# walk_unproved: a run of the machine, forwards and backwards

`verne walk FILE` steps through a run by source lines, goes back, and says which line last changed a variable or a field.
It drives the machine of [`eval`](../eval) one move at a time and reads its state, so what it shows is that state.
It is a try-out for RFC 02 and **unproved**: tests are what checks it.

**Use it when** a program prints something wrong and you want to walk back from there, or want to hand someone a moment of a run as a line of text.

**Not for** running programs (use [`cli`](../cli)'s `verne`), and not for a program with `try`, which lowering doesn't take yet.

## Main items

| Module | What it has |
|---|---|
| `lines` | The line of each lowered statement, and the names in scope there. Lowered code has neither. The module lowers the program a second time with marks in it, takes the marks out, and accepts the result only if what is left is the code that runs |
| `run` | `Walk`: `step` (one move), `next`, `enter` (into a call), `out`, `back`, `go` (to any place), and the states it keeps so that going back is fast |
| `look` | Names, values, `watch` and `last_change`, and `ask`, which runs an expression on a copy |
| `text`, `pack` | A moment as a line of text, and back: `save`, `save_short`, `paste` |
| `session` | The commands. `help` lists them |
| `page` | The whole walk as one web page |
| `laws` | The laws, tried at random points |

## Running it

```sh
bazel build //crates/verne/walk:walk_unproved
bazel-bin/crates/verne/walk/walk_unproved docs/frontier/rfc02/walk/week.jl
```

A whole session is in [session.txt](../../../docs/frontier/rfc02/walk/session.txt).

## How it is checked

`docs/frontier/rfc02/walk/laws.sh` tries them on every conformance program: going back after `next` or `into` is where you were; a run that was
walked about in ends as one that wasn't, and as `verne --machine` does; a saved run, pasted, is the same moment and goes on to the same end.
`back` after `next` is only promised from a line's start, and not across the end of a run that threw.

## Limits

- A pasted line names a version by its format alone. One from another version of Verne is refused if its code or its state differs.
- A page has the last 5,000 steps at most.
