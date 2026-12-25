# #773's program (#956): Julia names the old method's type with its world numbers.
struct Point
    x::Int
end
f(p::Point) = 1
struct Point
    x::Float64
end
f(1.5)
