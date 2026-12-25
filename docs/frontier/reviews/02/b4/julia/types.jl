# What the exception types are: which are mutable, their fields, and the fields' types.
for T in [DivideError, ErrorException, UndefVarError, MethodError, BoundsError, InexactError, TypeError,
          FieldError, DomainError, StackOverflowError, ArgumentError, KeyError, LoadError]
    println(T, " <: ", supertype(T), ismutabletype(T) ? "  mutable" : "  immutable", "  ",
            join(["$n::$t" for (n, t) in zip(fieldnames(T), fieldtypes(T))], ", "))
end
mutables = [n for n in names(Base; all=true) if !startswith(string(n), "#") && isdefined(Base, n)
            for T in [getfield(Base, n)] if T isa DataType && T <: Exception && ismutabletype(T)]
println("mutable exception types in Base: ", mutables)
