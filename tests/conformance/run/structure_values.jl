# compare: paths merged structure
# Values compared by the structure relation (#1537): each printed line that is one value in `show`'s
# syntax is read as a tree, and compared with Julia's as a tree. Verne has no unordered container yet,
# so nothing here is reordered: this holds the mode's plumbing, and that these lines read as values.
struct Point
    x::Int
    y::Float64
end
mutable struct Box
    v::Any
end
println((1, 2.5, "three", :four, 'c'))
println(((1, 2), (:a, "b"), ()))
println(Point(1, 2.0))
println(Box(Point(3, -0.0)))
println((nothing, true, 0x2a, 2.5, Inf, -Inf))
println((Int64, Point))
println("text line: ", 1 + 2)
println(-7)
