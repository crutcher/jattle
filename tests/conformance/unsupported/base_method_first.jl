# Base's `first` of a program's own iterator (#2064): Julia's generic `first` calls the program's
# `iterate`, which Verne's builtin can't, so the call is refused rather than a `MethodError`.
# Lifted by: #2065
struct Count
    n::Int
end
Base.iterate(c::Count, s = 1) = s > c.n ? nothing : (s, s + 1)
println(first(Count(3)))
