# `convert`'s MethodError shows `Core.TypeEgal{T}` for a type-valued argument
# Found by RFC 06's follow-up (docs/frontier/reviews/06/typeegal.md); the same family as #776.
# Exits 0 if Julia is right, 1 if the bug is there. The `note` lines are 1.14's designed changes,
# printed for the record; they don't set the exit code.
#
#   $JULIA --startup-file=no docs/frontier/reviews/06/typeegal_repro.jl
bug = false
check(what, ok) = (println(ok ? "ok    " : "BUG   ", what); ok || (global bug = true); nothing)
note(what, x) = println("note  ", rpad(what, 50), x)

println("Julia ", VERSION)
for (what, f) in ["push!(Int[], Float64)" => () -> push!(Int[], Float64),
                  "a = [1]; a[1] = Float64" => () -> (a = [1]; a[1] = Float64),
                  "convert(Type{Int}, Float64)" => () -> convert(Type{Int}, Float64)]
    msg = try f(); "no error" catch e; sprint(showerror, e) end
    shown = join(filter(!isempty, strip.(split(first(split(msg, "\n\n")), '\n'))), ' ')
    check(what * ": " * shown, !occursin("TypeEgal", msg))
end

# 1.14's design (JuliaLang/julia#62001; rc1's base/boot.jl `Core.Typeof`, base/generator.jl): a type's
# exact type is `Core.TypeEgal{T}`, and so is a type parameter bound from a type argument.
note("Core.Typeof(Int)", Core.Typeof(Int))
note("typeof(Iterators.map(Int, 1:2))", typeof(Iterators.map(Int, 1:2)))
note("... isa Generator{UnitRange{Int64}, Type{Int64}}", Iterators.map(Int, 1:2) isa Base.Generator{UnitRange{Int64}, Type{Int64}})
note("typeof(Base.splat(Pair))", typeof(Base.splat(Pair)))
# Inference run at run time (a call whose types aren't known when the caller is compiled, or any call
# under --compile=min) answers the exact type; folded at compile time it answers `DataType`.
S = Int
note("Base.promote_op(typeof, S), S = Int", Base.promote_op(typeof, S))
note("typeof.(Int[])", typeof.(Int[]))

exit(bug)
