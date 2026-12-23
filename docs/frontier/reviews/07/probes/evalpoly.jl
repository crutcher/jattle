# Optionally generated evalpoly(z::Complex, p::Tuple): the generated branch (taken by default) uses a
# different algorithm (r = 2x, s = |z|^2) from the fallback (Base.Math._evalpoly, complex Horner), which
# --compile=min takes. Count inputs where the two differ in bits.
using Random
function sweep()
    Random.seed!(1)
    d = 0; ex = nothing
    for _ in 1:10000
        z = complex(randn(), randn())
        p = Tuple(randn() for _ in 1:6)
        a = evalpoly(z, p); b = Base.Math._evalpoly(z, p)
        if a !== b
            d += 1
            ex === nothing && (ex = (z, p, a, b))
        end
    end
    println("differ in ", d, " of 10000")
    ex === nothing || println(ex)
end
sweep()
z = 0.7 + 0.3im; p = (0.1, -1.3, 2.7, 0.9, -0.4, 1.1)
println(evalpoly(z, p))
