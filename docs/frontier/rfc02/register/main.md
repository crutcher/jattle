# Where our design differs from `main`

A row closes when the two sides agree, when one lands, or when we undo ours. The evidence is what we'd show.

| Id | Status | We say | `main` has or plans | Evidence, and where it was raised |
|---|---|---|---|---|
| M1 | open | Every limit, call depth too, is outside of what a program means. A program sees one only if the host throws it in as an input | Depth is part of the semantics | a proved example that ends with 7 or 1 by the limit; one theorem for all limits (C2). Raised on crutcher/verne#921, 2026-12-25 |
| M2 | undone | We said that a compiler stage's code should run on an engine with a proved contract, and the definition stay on `CodeInfo` | Both evaluators move to the stage's code | D10: crutcher's step 0 moved lowering's proofs with about 360 mechanical lines, so there was no case left. Withdrawn on crutcher/verne#2191, 2026-12-25 |
| M3 | open | Load a function of `Base` from Julia's own source before writing it by hand; a hand-written one is a fast path that owes the same answers | Transcriptions now, Julia's source at M11 | C5, C6, C7. Raised on crutcher/verne#2060, two hours after the maintainer had answered crutcher/verne#1996 the other way for now: written by hand, except where a program's code is called. No reply yet. Our part: run both side by side, and bring what differs |
| M4 | open | What a write is answered depends on all that was said before, failed attempts too | It depends on the trace | F31. Also: `docs/design/text.md` 4.3 lets one built-in printer stand for many small ones because both write the same bytes. Once a write can fail that isn't enough: if the second of two writes is refused, the first has been printed, and one large write prints nothing. Raised on crutcher/verne#2191; the maintainer's answers of 2026-12-25 are on three other questions there |
| M5 | open | A call hands over the function and its arguments | It hands over the callee's first frame, whose size depends on the callee's code | `rfc02/meaning`, `Tables.antt`: most of it relates two such frames. Not raised yet |
| M6 | open | An immutable value is shared and holds no printed names | It's copied deep, with names | F20, F23 |
| M7 | open | Asking about a type changes nothing that a program could see | Each question writes the type store, which is part of the process | F26; in `rfc02/definition` types are terms |
| M8 | open | What two engines must agree on is what can be seen: output, questions, the ending, both ways | Exact agreement of the two evaluators, state and all | ours follows from theirs, so nothing has to give |
| M9 | open | Handlers for `try`, on both evaluators | None yet; M10 waits for them | on `rfc02/next`; crutcher/verne#1637. The port waits for layer 3 of crutcher/verne#2191. What `try` *means* doesn't: crutcher/verne#2091 waits for it, and it's being written |
| M10 | open | Tasks are a goal | `docs/SPEC.md` leaves them out for now | `rfc02/definition`: `Tasks.antt`, `Moves.antt` |
| M11 | undone | A theorem on `rfc02/next` said less than `main`'s, since it left out values that a program throws | – | repaired on `rfc02/meaning`, `lower/proofs/Thrown.antt` |
