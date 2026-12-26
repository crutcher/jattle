# Only the probes select concrete inputs. The proofs start at the functions.
mutable struct Box
    x::Int
end
function two_boxes(n)
    a = Box(n)
    b = Box(n + 1)
    a.x += b.x
    a.x + b.x
end

mutable struct PairBox
    a::Int
    b::Int
end
function two_fields(n)
    p = PairBox(n, 2)
    p.b += p.a
    p.a + p.b
end

function per_round(n)
    total = 0
    while n > 0
        total += Box(n).x
        n -= 1
    end
    total
end

function put_second!(v::Vector{Int}, w::Vector{Int})
    w[1] = v[1]
    w
end

function swap_first!(v::Vector{Int}, w::Vector{Int})
    x = v[1]
    v[1] = w[1]
    w[1] = x
    v
end

raise_word(n) = throw(n)

t001() = two_boxes(3)
t002() = two_fields(3)
t003() = per_round(4)
t004() = put_second!([1], [2])[1]
t005() = put_second!(Int[], [2])[1]
t006() = put_second!([1], Int[])[1]
t007() = swap_first!([1], [2])[1]
t008() = raise_word(7)
