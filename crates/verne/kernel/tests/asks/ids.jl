# asks: objectid itself 14 7
# asks: objectid inside 1 1
# asks: objectid none 3 0
# Seven objects asked twice, a value that holds one of them, and a number, a symbol and a string, whose ids need no address.
mutable struct Box; x::Int; end
struct Holder; a::Box; b::Int; end
function f()
    v = Any[Box(i) for i in 1:7]
    for _ in 1:2, b in v
        objectid(b)
    end
    objectid(Holder(v[1], 3)), objectid(5), objectid(:a), objectid("abc")
end
f()
