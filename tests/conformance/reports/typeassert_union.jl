# A failed type assertion on a union (#2080), at the top level.
x = 1
x::Union{Nothing, String}
