# Base.reverse!(::Vector{Int}). Exchange the two ends and keep the middle.
t001() = reverse!([1, 2, 3])[1]
t002() = reverse!([1, 2, 3, 4])[1]
t003() = length(reverse!(Int[]))
t004() = reverse!([1], 0, 1)[1]
t005() = reverse!([1], 1, 2)[1]
# An arbitrary loop state may miss a bound even when entry never will.
t006() = Int[][1]
t007() = setindex!(Int[], 1, 1)[1]

# The one-argument wrapper enters the loop in the three-argument method.
# Both finished ends have length d. Reversing just the middle completes the job.
#= flatten
{"function":"reverse!", "types":["Vector{Int}"], "module":"Reverse", "source":"array.jl", "line":2292, "loopLine":2338}
abbrev pub head : ℕ → ℕ → ℕ → List ℕ → Option Answer
head f N d xs = from67 f 1 N (suc d) (suc d) (N - d) N N 1 1 1 1 (N / 2) xs
abbrev pub done : List ℕ → Option Answer
done xs = some (returned xs)
abbrev pub Invariant : ℕ → ℕ → List ℕ → List ℕ → List ℕ → Type 0
Invariant f N p m q = head f N (len p) (join p (join m q)) ≡ done (join p (join (reverse m) q))
=#
