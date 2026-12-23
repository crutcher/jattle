# What inference answers for each row of Verne's builtins table (`crates/verne/eval/specs/Builtins.antt`,
# the rows from line 46), at concrete argument types and at `Any` ones (RFC 06, Follow-up work item 2).
# These are the answers stage 1's `tfunc` column would hold, recorded as data per Julia version.
#
#   $JULIA --startup-file=no [--compile=min] docs/frontier/reviews/06/builtin_rows.jl > OUT.tsv
#
# It runs on the Julia being measured (1.12.6, 1.14.0-rc1, a nightly, a patched build), so it uses
# nothing newer than 1.12. Each line: row name, argument types, `Base._return_type`'s answer.

struct S end   # a struct of Main's own, for the property rows
mutable struct M; x::Int64; end

const ROWS = Any[
    ("+",  +,  [(Int64, Int64), (Float64, Float64), (Int64, Float64), (Bool, Bool), (Int64,)], [(Any, Any), (Any, Int64)]),
    ("-",  -,  [(Int64, Int64), (Float64, Int64), (Int64,), (Bool,)], [(Any, Any), (Any,)]),
    ("*",  *,  [(Int64, Int64), (Float64, Bool), (Int64, Int64, Int64)], [(Any, Any)]),
    ("÷",  ÷,  [(Int64, Int64), (Float64, Float64), (Bool, Bool)], [(Any, Any)]),
    ("div", div, [(Int64, Int64), (Float64, Int64)], [(Any, Any)]),
    ("%",  %,  [(Int64, Int64), (Float64, Float64)], [(Any, Any)]),
    ("rem", rem, [(Int64, Int64), (Int64, Float64)], [(Any, Any)]),
    ("mod", mod, [(Int64, Int64), (Float64, Float64)], [(Any, Any)]),
    ("fld", fld, [(Int64, Int64), (Float64, Int64)], [(Any, Any)]),
    ("cld", cld, [(Int64, Int64), (Float64, Int64)], [(Any, Any)]),
    ("&",  &,  [(Int64, Int64), (Bool, Bool), (Int64, Bool)], [(Any, Any)]),
    ("|",  |,  [(Int64, Int64), (Bool, Bool)], [(Any, Any)]),
    ("⊻",  ⊻,  [(Int64, Int64), (Bool, Bool)], [(Any, Any)]),
    ("xor", xor, [(Int64, Int64), (Bool, Int64)], [(Any, Any)]),
    ("<<", <<, [(Int64, Int64), (Bool, Int64)], [(Any, Any)]),
    (">>", >>, [(Int64, Int64), (Int64, Bool)], [(Any, Any)]),
    (">>>", >>>, [(Int64, Int64)], [(Any, Any)]),
    ("==", ==, [(Int64, Int64), (Int64, Float64), (Nothing, Int64), (Tuple{Int64, Int64}, Tuple{Int64, Int64})], [(Any, Any), (Any, Int64)]),
    ("!=", !=, [(Int64, Int64), (Float64, Bool)], [(Any, Any)]),
    ("≠",  ≠,  [(Int64, Int64)], [(Any, Any)]),
    ("<",  <,  [(Int64, Int64), (Int64, Float64)], [(Any, Any)]),
    ("<=", <=, [(Int64, Int64), (Float64, Float64)], [(Any, Any)]),
    ("≤",  ≤,  [(Int64, Int64)], [(Any, Any)]),
    (">",  >,  [(Int64, Int64), (Float64, Int64), (Bool, Int64)], [(Any, Any), (Any, Int64)]),
    (">=", >=, [(Int64, Int64)], [(Any, Any)]),
    ("≥",  ≥,  [(Int64, Int64)], [(Any, Any)]),
    ("===", ===, [(Int64, Int64), (Int64, Nothing)], [(Any, Any)]),
    ("≡",  ≡,  [(Int64, Float64)], [(Any, Any)]),
    ("!==", !==, [(Int64, Int64)], [(Any, Any)]),
    ("≢",  ≢,  [(Int64, Int64)], [(Any, Any)]),
    ("!",  !,  [(Bool,)], [(Any,)]),
    ("~",  ~,  [(Int64,), (Bool,)], [(Any,)]),
    ("println", println, [(), (Int64,), (Int64, Float64)], [(Any,)]),
    ("print", print, [(Int64,), (Tuple{Int64, Bool},)], [(Any,)]),
    ("/",  /,  [(Int64, Int64), (Float64, Int64), (Bool, Bool)], [(Any, Any), (Any, Int64)]),
    ("Float64", Float64, [(Int64,), (Bool,), (Float64,)], [(Any,)]),
    ("Int64", Int64, [(Float64,), (Bool,), (Int64,)], [(Any,)]),
    ("Bool", Bool, [(Int64,), (Float64,)], [(Any,)]),
    ("tuple", tuple, [(), (Int64,), (Int64, Float64), (Type{Int64},)], [(Any,), (Any, Any)]),
    ("length", length, [(Tuple{Int64, Int64},), (UnitRange{Int64},), (String,)], [(Any,)]),
    ("getindex", getindex, [(Tuple{Int64, Float64}, Int64), (UnitRange{Int64}, Int64), (Tuple{Int64, Int64}, Int64)], [(Any, Int64), (Any, Any)]),
    ("getfield", getfield, [(Tuple{Int64, Float64}, Int64), (Complex{Int64}, Symbol)], [(Any, Int64), (Any, Symbol)]),
    ("indexed_iterate", Base.indexed_iterate, [(Tuple{Int64, Float64}, Int64), (Tuple{Int64, Float64}, Int64, Int64)], [(Any, Int64)]),
    (":",  (:), [(Int64, Int64), (Int64, Int64, Int64), (Float64, Float64)], [(Any, Any)]),
    ("first", first, [(UnitRange{Int64},), (Tuple{Int64, Float64},), (String,)], [(Any,)]),
    ("last", last, [(UnitRange{Int64},), (Tuple{Int64, Float64},)], [(Any,)]),
    ("iterate", iterate, [(UnitRange{Int64},), (UnitRange{Int64}, Int64), (Tuple{Int64, Float64},), (Tuple{Int64, Float64}, Int64)], [(Any,), (Any, Any)]),
    ("lastindex", lastindex, [(UnitRange{Int64},), (Tuple{Int64, Int64},), (String,)], [(Any,)]),
    ("firstindex", firstindex, [(UnitRange{Int64},), (Tuple{Int64, Int64},)], [(Any,)]),
    ("typeof", typeof, [(Int64,), (Float64,), (Tuple{Int64, Bool},), (Type{Int64},), (Union{Int64, Float64},)], [(Any,)]),
    ("isa", isa, [(Int64, Type{Int64}), (Int64, Type{Float64}), (Float64, Type{Real})], [(Any, Type{Int64}), (Any, Any)]),
    ("<:", <:, [(Type{Int64}, Type{Real}), (Type{Int64}, Type{Float64})], [(Any, Any)]),
    ("getproperty", getproperty, [(Complex{Int64}, Symbol), (M, Symbol)], [(Any, Symbol)]),
    ("setproperty!", setproperty!, [(M, Symbol, Int64), (M, Symbol, Float64)], [(Any, Symbol, Any)]),
    ("fieldtype", fieldtype, [(Type{Complex{Int64}}, Symbol), (Type{M}, Int64)], [(Any, Any)]),
    ("convert", convert, [(Type{Float64}, Int64), (Type{Int64}, Float64), (Type{Int64}, Int64)], [(Any, Any), (Type{Int64}, Any)]),
]

sig(ts) = "(" * join(map(string, ts), ", ") * ")"

for (name, f, conc, abst) in ROWS
    for (kind, sigs) in (("concrete", conc), ("Any", abst))
        for ts in sigs
            T = Tuple{ts...}
            ans = try
                string(Base._return_type(f, T))
            catch e
                "error: " * sprint(showerror, e)[1:min(end, 60)]
            end
            println(name, '\t', kind, '\t', sig(ts), '\t', ans)
        end
    end
end
