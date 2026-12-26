# Compact program bytes

Every row is one tag byte followed by an unsigned 64-bit little-endian
number n. There is no header. A partial row fails decoding. All other
rows have a meaning in [decoded](checkpoint/specs/Lib.antt).

Start with no methods, constants, arguments, slots or statements, entry
zero, the Int64 word zero, and three sources a, b, c all pointing at
slot zero. The pending expression reads slot zero. Setting a source
shifts b to a and c to b before placing the new source in c. Sources
describe future reads. Expressions do not run until an emitted statement
executes. Numbers not used by a tag are ignored.

| Tag | Operation |
|---|---|
| 0 | Set word to Int64 with bit pattern n |
| 1, 2 | Set word to false, true |
| 3, 4 | Set word to ordinary function n, intrinsic n |
| 5, 6 | Set word to egal, type with declaration number n |
| 7, 8, 9 | Set word to isa, typeassert, nothing |
| 10, 11 | Set word to module n, Int32 with the low 32 bits of n |
| 12 | Append the word to the constant table |
| 13, 14 | Set entry to function n, append the word to the argument list |
| 15 | Append one unnamed slot to the current routine |
| 16, 17, 18 | Shift in a literal of the word, slot n, SSA value n |
| 19, 20 | Set expression to read c, read constant n |
| 21, 22, 23 | Set expression to call c(), b(c), a(b,c) |
| 24, 25 | Emit evaluation of the expression, assignment of it to slot n |
| 26, 27 | Emit unconditional jump to n, jump to n if c is false |
| 28, 29 | Emit return c, enter handler at n with unchanged scope |
| 30, 31 | Emit skip, emit a refusal |
| 32 | Append a routine with profile n and clear its slot and code buffers |
| 33, 34, 35 | Set expression to box c as a record, read its field from c, update the field of b to c |
| 36, 37 | Set expression to allocate c Int64 cells, locate cell c of b |
| 38, 39 | Set expression to read through reference c, set through reference b to c |
| 40, 41 | Set expression to declare a fresh weak, strong global |
| 42 | Emit latestworld |
| 43 | Set word to tuple |
| 44, 45, 46 | Set expression to query the global's type, store c in it, read it |
| 47 | Emit leave of one handler |
| 48 | Set expression to read the length of Memory c |
| 49, 50, 51 | Set expression to construct a Ref of c, read Ref c, store c in Ref b |

The record and Ref have the same single-field model. A runtime flag
distinguishes their operations. A receiver of the wrong kind refuses.

Global operations 40, 41 and 44–46 address module 2 with the low byte of
n as the entire name. Heap references and pairs arise during execution.
Allocation 36 creates zeroed cells. References use one-based positions.
Method and constant indices start at zero. Slots, statements, SSA indices
and branch targets start at one. Slot one is self. Tag 32 keeps the word,
sources and expression. Any unclosed routine is left out at end of input.

Profiles list the arguments after self. In order from 0 through 9 these are
`()`, `(Int64)`, `(Int64,Int64)`, `(Bool)`, `(Type{Int32},Int64)`,
`(Type{Int32},Int32)`, `(Box,Int64)`, `(Memory)`, `(Memory,Int64)` and
`(Memory,Memory)`. Here Memory has Int64 elements. Unknown profiles
mean 0. An unknown tag acts as 31. Its model is an evaluation of
`the_exception`, which this interpreter always refuses before moving.
Missing code or invalid operands can also lead to refusal. The decoder
checks the size of the initial world. It does not validate control flow.

For example, the four rows `(0,42) (16,0) (28,0) (32,0)` give the only
routine a body returning 42. Calling it and returning take two moves.
[pack](lower.ts) writes rows without consulting an export.
