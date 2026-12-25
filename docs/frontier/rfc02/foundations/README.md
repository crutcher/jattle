# Foundations: small models behind RFC 02's design

A model language with calls, output, input and exceptions, small enough to try a design in an hour. 25 modules, 476 declarations, no hole and no axiom, about 4 s from nothing. Nothing here is about Verne's own evaluators; `rfc02/meaning` has the theorems about those.

```bash
RATTLE=PATH-TO-RATTLE ANTT=PATH-TO-ANTT ./run.sh check --no-cache src
```

| To see | Look at |
|---|---|
| Limits that no program can notice: a larger one only turns a stop into an answer | `Limits.antt`: `stays` |
| **What is lost if a program can catch a limit:** `asks_room` finishes with 7 where there's no room for a call, and with 1 where there is. Both runs end normally | `Catchable.antt`: `no_room`, `some_room`, `not_stays_caught` |
| A machine without a stack of its own, and what a program means as a tree | `Machine.antt`, `Meaning.antt`, `Itree.antt` |
| Loops and calls, right for every number of turns | `Loops.antt`, `LoopsCorrect.antt`, `LoopsDeep.antt` |
| Handlers | `Handlers.antt`, `HandlersWeak.antt` |
