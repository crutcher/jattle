# Loops that the random tests broke after the reviewer's, made smaller.
module LoopSet
module M1Leaves            # leaves in a later lane, after an inner loop that stores
f(c, r, o, m) = begin
    s2 = false
    for i in 1:2:length(c)
        0 != r[i - s2] && return 1
        j1 = 0
        while j1 < mod(c[i], 9) && i < c[i]
            j1 += 1; m[i] = false
        end
        s2 = o[i]; r[i] = 0
    end
    0
end
args(n) = (Int32[mod(7i, 23) for i in 1:n], Int32[i % 5 == 3 ? 1 : 0 for i in 1:n], [i % 3 == 0 for i in 1:n], trues(n) |> Vector{Bool})
end
module M2Break             # an error and a `break` in an inner loop of fixed length
f(a, d, k) = begin
    for i in eachindex(a)
        j1 = 0
        while j1 < k
            j1 += 1
            a[i] > 2.5 && throw(ArgumentError("x"))
            d[i] <= d[i] && break
        end
    end
    0
end
args(n) = ([i == n ? 2.0 : 1.0 for i in 1:n], fill(Int32(1), n), 3)
bad(n) = ([i == n ? 3.0 : 1.0 for i in 1:n], fill(Int32(1), n), 3)
more(n) = ([i == n ? 3.0 : 1.0 for i in 1:n], fill(Int32(1), n), 0)
end
module M3NoTurn            # the same, but the inner loop has no turn
using ..M2Break: f, more
args(n) = more(n)
end
const ENTRIES = [M1Leaves, M2Break, M3NoTurn]
end
