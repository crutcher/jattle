# Architectural decision records

Each decision that shapes how Verne is built has a folder here, named with its number and a short
name. The folder's `README.md` is the decision: its context, what was decided and what follows from
it. A decision that is applied case by case has a file for each case beside it, named with its own
number, which says what the case was and how the decision applies.

A decision is changed by a new one that replaces it, and never by editing the old one. Cases are
added as they come.

| Number | Decision | Status |
|---|---|---|
| [0001](0001-fix-proven-julia-bugs/README.md) | Verne may fix a proven bug in Julia instead of copying it | Accepted |
| [0002](0002-prove-to-a-proxy-at-the-boundary/README.md) | Prove to a proxy at every boundary with the outside world; one thin host per real system | Accepted |
| [0003](0003-build-our-own-surface/README.md) | Where Rattle's surface is thin, build our own clean library over its machinery | Accepted |
