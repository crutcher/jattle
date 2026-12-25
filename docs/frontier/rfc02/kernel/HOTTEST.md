# Which twenty methods would pay for native code?

Counted on the kernel (`--profile`), over 203 of the 204 conformance programs (without `many_methods`): 4.06 billion steps, each step credited to the method whose code it is. Nearly all of them are Julia's own parser and lowerer reading the program, and `show`; the programs themselves are small.

| | Method | Share of all steps |
|---|---|---|
| 1 | `isprimitivetype(t)` | 6.5% |
| 2 | `checkbounds(Bool, A, i)` for an array (essentials.jl:385) | 4.0% |
| 3 | `getproperty(x, f::Symbol)` (Base_compiler.jl:59) | 3.5% |
| 4 | `unwrap_unionall(t)` | 3.4% |
| 5 | `iterate(t::Tuple, i)` | 2.8% |
| 6 | `reinterpret(T, x)` | 2.4% |
| 7 | `checkbounds(A, I...)`, which asks the one above and throws (essentials.jl:389) | 2.0% |
| 8 | `length(a)` | 1.9% |
| 9 | `<=(x, y)` | 1.9% |
| 10 | `==(x, y)` | 1.9% |
| 11 | `sym_in(s, t)` | 1.7% |
| 12 | `Int64(x)` | 1.6% |
| 13 | `+(x, y)` | 1.6% |
| 14 | `getindex` of an array | 1.5% |
| 15 | `getindex` of a tuple | 1.4% |
| 16 | `getproperty(x::Type, f)` (Base_compiler.jl:53) | 1.4% |
| 17 | `&(x, y)` | 1.1% |
| 18 | `indexed_iterate(t, i)` | 1.1% |
| 19 | `getproperty(x::Module, f)` (Base_compiler.jl:52) | 1.1% |
| 20 | `convert(T, x)` | 1.0% |

**All twenty take 43.7% of the steps, and the first 45 take 56.5%.** So twenty native methods make a run at most 1.8 times as fast, and no list of methods makes it 10 times as fast: the rest is spread over thousands.

What that says:

- **Twenty native methods aren't worth a proof each, except for one.** `reinterpret` asks `isprimitivetype` twice, which asks `unwrap_unionall`, to learn something that never changes for a type. These three are about 12% of everything. Answering that one question from the type (a flag, as rc1 has it) is a small lemma about types and not about a method.
- **Most of the others are one or two primitives with a call around them** (`+`, `<=`, `length`, `getindex`). What costs is the call: frames, arguments, dispatch. Putting such a body in the place of the call pays for all of them at once, and `meaning` has proved the shape of theorem that allows it (an engine may run another body than the program's own at every call).
- The profile is of a front end that reads small programs. A program that computes for a minute has another one; the 204 don't show it.
