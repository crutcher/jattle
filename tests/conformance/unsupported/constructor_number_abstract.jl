# As `constructor_number`, called by a program's abstract type (#1104).
# Lifted by: #1104
abstract type Count <: Integer end
struct Few <: Count
    n::Int
    m::Int
end
println(Count(Few(1, 2)))
