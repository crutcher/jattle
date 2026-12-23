# What the specs would look like in Haskell, by hand

For [RFC 11](../../rfcs/11-proofs-about-programs.md). 2026-12-23. Verne read at `1bde1a2`. **The Haskell here
hasn't been compiled:** there is no Haskell compiler on the machine this was written on, and installing one
wasn't part of this work.

**The yardstick.** The maintainer's comment on
[crutcher/verne#864](https://github.com/crutcher/verne/issues/864#issuecomment-8004740319) says that aligning
the specs with standard functional programming "would make an AnTT+Rattle ⇒ Haskell translation direct; that
translation is the motivation and the yardstick, **not** a task now". This file tries it on two small pieces:
`Step` with its state monad, and `teq`.

**The answer in short.**

1. `teq` goes over line for line. A Haskell reader can check it without knowing AnTT.
2. The monad does too, and doing it found an error: four files in the repository name the wrong Haskell type for
   it, one that would lose Julia's output and assignments when a program throws.
3. What is direct isn't yet idiomatic. `reval` still passes its state by hand in most places.
4. A readable document needs the same generator as a Haskell translation, plus prose and a check against the
   conformance programs.

## Example 1: `Step` and its state monad

AnTT, `crates/rattle/facts/lemmas/State.antt` (comments and most combinators left out):

```antt
pub data Step (E : Type 0) (A : Type 0) : Type 0 where
  done : A → Step E A
  stop : E → Step E A

abbrev pub St : Type 0 → Type 0 → Type 0 → Type 0
St S E A = S → Step E A × S

ret a s = (done a, s)
throw e s = (stop e, s)

bind_step (done a, s) k = k a s
bind_step (stop e, s) k = (stop e, s)

bind m k s = bind_step (m s) k

each f [] s = (done [], s)
each f (x ∷ xs) s = bind_step (f x s) (λ b. bind (each f xs) (λ bs. ret (b ∷ bs)))
```

Haskell, literally:

```haskell
data Step e a = Done a | Stop e

newtype St s e a = St { runSt :: s -> (Step e a, s) }

instance Functor (St s e) where
  fmap = liftM

instance Applicative (St s e) where
  pure a = St (\s -> (Done a, s))
  (<*>)  = ap

instance Monad (St s e) where
  m >>= k = St $ \s -> case runSt m s of
    (Done a, s') -> runSt (k a) s'
    (Stop e, s') -> (Stop e, s')

throw :: e -> St s e a
throw e = St (\s -> (Stop e, s))
```

`each` is then `mapM`. Its proof that it is (`each-is-mapM`, in `StateControl.antt`) is what a translator would
rely on to print the short name. The monad laws, which AnTT proves (`left-id`, `right-id`, `assoc`), become a
comment. Haskell programmers assume them.

### This is `ExceptT e (State s)`, not `StateT s (Except e)`

Haskell's library has both, and they differ in one thing:

| Haskell type | Is the function | After a stop |
|---|---|---|
| `ExceptT e (State s) a` | `s -> (Either e a, s)` | the state goes on |
| `StateT s (Except e) a` | `s -> Either e (a, s)` | the state is gone |

`St S E A` is the first. `State.antt`'s own comment says so in words, "the state goes on either way", and then
names the second: "Haskell's `StateT S (Except E)`". Four files have that name, or `StateT S (Either …)`, which
is the same type:

- `crates/rattle/facts/lemmas/State.antt:2`
- `crates/rattle/facts/README.md:33` and `:47` (its table of Haskell names)
- `crates/verne/eval/specs/Monad.antt:2` and `:15`
- `crates/verne/eval/README.md:72`

The specs are right; the comments aren't. It matters because Julia keeps what a program did before it threw
(*measured*, 1.14.0-rc1):

```julia
x = 1
print("before ")
try
    global x = 2
    error("stop")
catch
end
println(x)           # prints: before 2
```

In Verne, `run_program` gives back the process with its globals and its output after an uncaught error
(`lower/specs/Run.antt:133-134`). A translation that followed the README's table would lose both. Where a clause
reads the state of a stopped step, as `run_stmts` does there, it wouldn't typecheck, so the mistake would show.
In code written only with the monad's own operations it would typecheck and be wrong. (By reading: no Haskell
was compiled.) **Fix (documentation only):** write `ExceptT E (State S)` in those places.

## Example 2: `teq`, equality of types

Two stored types are equal when each one's atoms are all covered by the other. AnTT,
`crates/verne/types/specs/Atoms.antt:304`:

```antt
abbrev pub teq : List Node → List Decl → ℕ → ℕ → Bool
teq store ds t u = (ltb t (length store) && ltb u (length store))
  && (all_covered (λ q. cover (deep store) store ds q u) (atoms (length store) (bound store) store t)
    && all_covered (λ q. cover (deep store) store ds q t) (atoms (length store) (bound store) store u))
```

Haskell:

```haskell
type Handle = Natural        -- a type's index in the store
type Store  = [Node]

teq :: Store -> [Decl] -> Handle -> Handle -> Bool
teq store ds t u =
  (t < len store && u < len store)
    && (all (\q -> cover (deep store) store ds q u) (atoms (len store) (bound store) store t)
     && all (\q -> cover (deep store) store ds q t) (atoms (len store) (bound store) store u))

-- Atoms.antt:296-299: steps enough for covering.
deep :: Store -> Natural
deep store = len store * (len store + 1) + 1

-- Atoms.antt:189-211: longer than any tuple's list in the store.
bound :: Store -> Natural
bound store = 1 + maximum (0 : map width store)

width :: Node -> Natural
width (Tuple xs)    = len xs
width (Vararg xs _) = len xs
width _             = 0
```

And `cover`, one level down (`Atoms.antt:254-262`), where the fuel shows:

```haskell
-- Whether type h covers atom p, in at most `fuel` steps down the store.
cover :: Natural -> Store -> [Decl] -> Atom -> Handle -> Bool
cover 0    _     _  _ _ = False
cover fuel store ds p h =
  case store `at` h of
    Just n  -> coversNode (cover f store ds) equal (memberKinds store) ds p n
    Nothing -> False
  where
    f = fuel - 1
    equal t u = all (\q -> cover f store ds q u) (atomsOf t)
             && all (\q -> cover f store ds q t) (atomsOf u)
    atomsOf   = atoms (len store) (bound store) store
```

**What the translation did, step by step:**

| In AnTT | In Haskell | Mechanical? |
|---|---|---|
| `ℕ` | `Natural` | Yes, but see subtraction below |
| `ltb a b`, `eqb a b` | `a < b`, `a == b` | Yes, by a table |
| `all_covered` | `all` | Only if the translator knows that they are equal. Otherwise it prints `allCovered` and its two clauses |
| `zero` / `suc f` clauses | a `0` clause, then `f = fuel - 1` | Yes. Haskell has no `suc` patterns |
| `elim e [ \| some n ↦ … ]` | `case e of Just n -> …` | Yes |
| `get_elem?`, `length` | `at`, `len`, written over `Natural` | Yes, with a page of helpers. The Prelude's use `Int` |
| `widest`'s recursion | `maximum (0 : …)` | No, this was a choice. The literal version is longer |
| `abbrev`, `pub`, `unfoldable` | nothing | Yes: they are for the prover |

**What a reader gains.** The Haskell `teq` says the same thing in the same order, so a reader can hold the two
side by side. What it can't say is that `teq` *is* equality of members. That is a theorem (`teq-members`,
`types/lemmas/Equal.antt:169`), and it is the reason to believe the definition. A rendering that drops the
proofs should print the statement as a sentence, with a link: "proved: `teq t u` holds exactly when `t` and `u`
have the same values".

## What a translation of all the specs would need

*Measured* at `1bde1a2`, over `crates/verne/*/specs/*.antt`: 71 files, 16,094 lines, 10,863 without comments and
blank lines. The largest are `syntax` (3,286 code lines), `eval` (1,971), `lower` (1,686) and `types` (1,549).

**Easy, and most of it.** The specs are first-order functions over plain data, by clauses. They hold four
statements with a proof about them (`emit-tell`, `raised-tell`, `emit_all-tell`, `steps-foldM`; one more,
`run_at-cont`, is `refl`), and the lenses' and monads' law fields. All can be erased. The 23 definitions that
return a type are type synonyms or statements for proofs, such as `WellFormed`. One of those shouldn't just be
erased: `subtype` (`types/specs/Sets.antt:151`) is what `<:` *means*, set inclusion, and `is_sub` is only the
way to decide it. Haskell can't run it, so it has to be printed as a sentence.

**Four hazards,** where a literal translation is wrong or crashes:

1. **Subtraction stops at 0** in AnTT. On Haskell's `Natural` it throws. 132 code lines in the specs have a ` -
   `. Each needs a `monus`, or a reason why it can't go below 0. `atoms_node`'s `L - length xs` (`Atoms.antt`)
   is one, safe because `L` is `bound store`.
2. **Division by 0** throws in Haskell. In AnTT `x / 0` is 0 and `x % 0` is `x` (checked by `refl`). 25 code
   lines have ` / `, 49 have ` % `.
3. **The state after a stop,** Example 1.
4. **Types that Rattle generates.** `Node`, `Decl`, `Head`, `Value` come from the code's `enum`s and `struct`s
   (`Rattle.types.types`), not from an `.antt` file. The translator has to read them too, from the `.rt` files
   or from the generated modules.

**Direct isn't idiomatic yet.** `reval` is a monad since #864 (`flow-core`, `lower/specs/Reval.antt:111`), but
its clauses mostly pass the state by hand. 48 of its code lines mention `then_r`, `then_vals`, `bind_view` or
`bind_split`; 6 mention a library combinator such as `mapM` or `zoom`. An example is `x; y` (`Reval.antt:560`):

```antt
reval (suc f) c (r_seq x y) s = then_r (reval f c x s) (λ w s1. reval f c y s1)
```

Literally, that is Haskell with `s` and `s1` in it. What a Haskell programmer would write, and what #864's rule
asks for ("keep the idiomatic equation as a lemma"), is

```haskell
eval c (Seq x y) = eval c x >> eval c y
```

with the fuel and the context in a `ReaderT`. The two are equal here, and `reval`'s clauses for sequences,
assignments and calls all have this shape. So the way there is #864's own: a lemma per clause, or rewriting the
clause. *Forecast:* about 90 definitions in `Reval.antt`, most of them one short lemma, two to four sessions
with builds, and a risk that proofs in `Refine.antt` (4,978 lines) that compute through the old shape need
changes. `while` is the one clause that needs a thought: `break` and `continue` are stops that the loop catches,
so in Haskell they are `ExceptT`'s `catchE`, which `bind_view loop_view` already is (`Reval.antt:403-425`).

**The rest of #864's monads** (`crates/rattle/facts/lemmas`) go over by name, by reading:

| facts | Haskell | Note |
|---|---|---|
| `Reader`, with `ask`, `asks`, `local` | `Control.Monad.Reader` | The same type, a function from the environment |
| `Writer`'s `tell_at`, `listen_at`, `censor_at` | A log kept in a state, through a lens: `modify` on that part | Not Haskell's `WriterT`: the log is a field of the state, so it survives a stop, as output must |
| `Control`'s `join`, `void`, `liftM2`, `when`, `unless`, `mapM` | `Control.Monad`'s | They take the monad as an argument (`MonadCore`), where Haskell has a class. `forever` is left out, since it isn't total |

**The checker for it.** No theorem would relate the Haskell to the AnTT. The test is to run both on the same
programs: the 98 in `tests/conformance/run` and the 25 in `reports`. SpecTec's authors ran the interpreter that
they generated from WebAssembly's spec on the standard's own tests, and that is what turns "a translation" into
evidence.

## Haskell or a document?

They share the hard part, which is reading the specs' syntax tree, and differ in what they print.

| | Haskell | A document |
|---|---|---|
| Reader | Someone who writes functional programs | A Julia user, or a compiler writer |
| Runs | Yes, so it can be tested against Verne | No |
| Shows | Every definition | Chosen clauses, with prose, examples and the claims' status |
| Goes stale | If it isn't regenerated | The prose does, even when the clauses are regenerated |
| Needs first | The table and the hazards above | The same, and someone to write the prose |

**Recommendation.** Keep to the maintainer's order: Haskell as a yardstick for #864 now, not a task. When a
rendering is wanted, build the *reader of the specs* once and let the first output be the document, clause by
clause, in this Haskell-like notation. [while-break-continue.md](while-break-continue.md) showed that AnTT's own
notation needs a page of introduction first (`cond`, `elim`, `.0`), and most of that page goes away with `if`,
`case` and named fields. *Forecast:* a reader and printer for the specs' subset of AnTT, 1,000 to 2,000 lines of
a scripting language, plus the page of helpers. AnTT has no such export today: `antt-export` writes the kernel's
stored items as bytes, for other checkers, after elaboration, so not the clauses a person wrote.
