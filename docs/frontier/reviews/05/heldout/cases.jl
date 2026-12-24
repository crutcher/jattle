# The known wrong answers of Julia's `<:`, as tests held out from the model (RFC 05).
#   julia +1.14.0-rc1 --startup-file=no heldout/cases.jl          this Julia, the model and `verdict`
#   julia --startup-file=no heldout/cases.jl julia                any version: Julia's answers only
# Each case carries the right answer and a check of it that asks only queries the bugs don't touch: a value
# in one side alone, a witness for the variables, or pieces that cover the left side.
const ONLY_JULIA = "julia" in ARGS || !isdefined(Core, :TypeEgal)
if !ONLY_JULIA
    isdefined(@__MODULE__, :SubModel) || include(joinpath(@__DIR__, "..", "model.jl"))
    using .SubModel
end
isdefined(Base.Experimental, Symbol("@compiler_options")) && @eval Base.Experimental.@compiler_options compile=min optimize=0 infer=false   # runs once: interpret it

struct Case
    bug::String
    label::String
    x::Any
    y::Any
    right::Bool
    check::Any
end
const CASES = Case[]
add(bug, label, x, y, right, check) = push!(CASES, Case(bug, label, x, y, right, check))

const U3 = Union{Int8,Int16,Int32}
const PAIRS = Union{Tuple{Union{Int8,Int16},Union{Int8,Int16},Union{Int8,Int16}},
                    Tuple{Union{Int16,Int32},Union{Int16,Int32},Union{Int16,Int32}},
                    Tuple{Union{Int8,Int32},Union{Int8,Int32},Union{Int8,Int32}}}
const V3 = (Int8(1), Int16(1), Int32(1))
add("540", "three equal unions", Tuple{U3,U3,U3}, PAIRS, false, (x, y) -> V3 isa x && !(V3 isa y))
add("540", "the same as a Vararg", Tuple{Vararg{U3}},
    Union{Tuple{Vararg{Union{Int8,Int16}}},Tuple{Vararg{Union{Int16,Int32}}},Tuple{Vararg{Union{Int8,Int32}}}}, false,
    (x, y) -> V3 isa x && !(V3 isa y))

add("579", "Vararg split by length", Tuple{Vararg{Int}}, Union{Tuple{},Tuple{Int,Vararg{Int}}}, true,
    (x, y) -> Tuple{} <: y && Tuple{Int,Vararg{Int}} <: y)
add("579", "with a wider tail", Tuple{Vararg{Int}}, Union{Tuple{},Tuple{Int,Vararg{Integer}}}, true,
    (x, y) -> Tuple{} <: y && Tuple{Int,Vararg{Int}} <: y)

add("598", "Type{Int} by its kinds, in a tuple", Tuple{Type{Int}}, Union{Tuple{DataType},Tuple{UnionAll}}, true,
    (x, y) -> Type{Int} <: Union{DataType,UnionAll} && Tuple{Union{DataType,UnionAll}} <: y)

# The same two with a type variable on the right, where set inclusion can't step in.
add("579", "with a variable on the right", Tuple{Vararg{Int}}, Union{Tuple{},Tuple{T,Vararg{T}}} where T, true,
    (x, y) -> x == Union{Tuple{},Tuple{Int,Vararg{Int}}} && Tuple{} <: y && Tuple{Int,Vararg{Int}} <: y)
# Met on real signatures, as `Tuple{typeof(hcat),Vararg{AbstractSparseMatrixCSC}}` below a union of two others.
add("579", "with a where in the element", Tuple{Vararg{Vector}}, Union{Tuple{Vararg{String}},Tuple{AbstractVector,Vararg{AbstractVector}}}, true,
    (x, y) -> Tuple{} <: y && Tuple{Vector,Vararg{Vector}} <: y)
add("598", "with a variable on the right", Tuple{Type{Int}}, Union{Tuple{DataType},Tuple{UnionAll},Tuple{Ref{T}}} where T, true,
    (x, y) -> Type{Int} <: Union{DataType,UnionAll} && Tuple{Union{DataType,UnionAll}} <: y)

const A915 = Tuple{Ref{W} where W>:Real, Int}
for U in (Union{Int,Float64}, Union{Int,String})
    add("915", "S<:$U", A915, Tuple{Ref{W} where W>:S, S} where S<:U, true,
        (x, y) -> Int <: U && x <: Tuple{Ref{W} where W>:Int, Int})
end
add("915", "no solution (control)", A915, Tuple{Ref{W} where W>:S, S} where S<:Union{Float64,String}, false,
    (x, y) -> (1.0 isa Int) == false && ("" isa Int) == false)

const F = Float64
add("926", "S<:T, T settled later", Tuple{String,Ref{F}}, Tuple{S,Ref{T}} where {S,S<:T<:F}, false,
    (x, y) -> !(String <: F))                                  # Ref{F} makes T Float64, and S holds String
add("926", "the same, variables swapped", Tuple{String,Ref{F}}, Tuple{S,Ref{T}} where {T<:F,S<:T}, false,
    (x, y) -> !(String <: F))
add("926", "bounds nothing satisfies", Tuple{Char,Int,Int}, Tuple{S2,S1,S1} where {S1<:Int,F<:S2<:Union{Char,S1}}, false,
    (x, y) -> !(F <: Union{Char,Int}))
add("926", "new in 1.14", Tuple{String,Ref{Ref{W} where W>:F}}, Tuple{S,Ref{Ref{W} where W>:T}} where {S,S<:T<:F}, false,
    (x, y) -> !(String <: F))

const IS = Union{Int,String}
const ALIAS = Ref{Ref{Ref{W}} where Union{Int,String}<:W<:Union{Int,String}}
add("identity", "one value, two bound objects", ALIAS, Ref{Ref{S}} where S, true,
    (x, y) -> x == Ref{Ref{Ref{IS}}} && Ref{Ref{Ref{IS}}} <: y)
add("identity", "the same with Int (control)", Ref{Ref{Ref{W}} where Int<:W<:Int}, Ref{Ref{S}} where S, true,
    (x, y) -> x == Ref{Ref{Ref{Int}}} && Ref{Ref{Ref{Int}}} <: y)
let x = Tuple{Union{Int,String},Real}, U1 = Union{Int,String}
    s1, s2 = TypeVar(:S, U1, Real), TypeVar(:S, x.parameters[1], Real)
    add("identity", "empty bounds, another object", x, UnionAll(s1, Tuple{s1,s1}), false, (x, y) -> !(String <: Real))
    add("identity", "empty bounds, the same object", x, UnionAll(s2, Tuple{s2,s2}), false, (x, y) -> !(String <: Real))
end

add("62464", "T = Union{Nothing,Vector}", Tuple{Type{Union{Nothing,Vector}},Nothing}, Tuple{Type{Union{T,Nothing}},T} where T, true,
    (x, y) -> x <: Tuple{Type{Union{Nothing,Vector}},Union{Nothing,Vector}})
add("diagonal", "two variables under Int", Tuple{T,S} where {T<:Int,S<:Int}, Tuple{T,T} where T, true,
    (x, y) -> x <: Tuple{Int,Int} && Tuple{Int,Int} <: y)

# Found by reading subtype.c for places that answer without finishing the search (gives-up.md). None was in
# the lists of bugs that RFC 05 started from.
const V = Union{Int,String}
struct D2{A,B} end; struct E1 end; struct E2 end; struct Z1{A} end; struct Q1{A<:Integer} end
add("540", "two alternatives, two elements", Tuple{V,V}, Union{Tuple{V,Int},Tuple{String,V}}, false,
    (x, y) -> (1, "a") isa x && !((1, "a") isa y))
add("540", "two variables for three members", Tuple{Vararg{Union{Int,String,F}}}, Tuple{Vararg{Union{T,S}}} where {T,S}, false,
    (x, y) -> (1, "a", 2.0) isa x && !((1, "a", 2.0) isa y))    # T and S are diagonal: one concrete type each
add("540", "two variables for Integer", Tuple{Vararg{Integer}}, Tuple{Vararg{Union{T,S}}} where {T,S}, false,
    (x, y) -> (Int8(1), Int16(1), Int32(1)) isa x && !((Int8(1), Int16(1), Int32(1)) isa y))
add("540", "a variable in one alternative", Tuple{V,V}, Union{Tuple{V,String},Tuple{Int,T} where T}, false,
    (x, y) -> ("a", 1) isa x && !(("a", 1) isa y))
add("540", "the same cause, a wrong no", Tuple{Union{Char,String},V}, Union{Tuple{Union{Char,String},Union{F,Int}},Tuple{T,String} where T}, true,
    (x, y) -> all(p -> p <: y, (Tuple{Char,Int}, Tuple{String,Int}, Tuple{Char,String}, Tuple{String,String})))
let c = Tuple{Tuple{Base.RefValue{Number},Int,Float64}}
    add("new: scope", "diagonal check against a variable out of scope", Tuple{(Tuple{Ref{T},T,T} where T<:Number)},
        Tuple{Tuple{Ref,S,S}} where S, false, (x, y) -> c <: x && !(c <: y))
end
let c = Tuple{Tuple{Int},Tuple{}}
    add("new: offset", "N+1 taken for N", Tuple{Tuple{Int,Vararg{Int,N}},Tuple{Vararg{Int,N}}} where N,
        Tuple{Tuple{Vararg{Int,M}},Tuple{Vararg{Int,M}}} where M, false, (x, y) -> c <: x && !(c <: y))
end
let c = Tuple{Tuple{Int},Val{Any}}
    add("new: any length", "Any taken for a length", Tuple{Tuple{Vararg{Int}},Val{Any}},
        Tuple{Tuple{Vararg{Int,N}},Val{N}} where N, false, (x, y) -> c <: x && !(c <: y))
end
let v = (Vector{Int}, Vector{S} where Int<:S<:Int)       # equal types, a DataType and a UnionAll
    add("new: type leaf", "Type{X} taken for concrete", Tuple{Type{Vector{Int}},Type{Vector{Int}}}, Tuple{T,T} where T, false,
        (x, y) -> v[1] isa Type{Vector{Int}} && v[2] isa Type{Vector{Int}} && !(Tuple{map(typeof, v)...} <: y))
end
add("new: four choices", "R above all four members", Ref{Union{D2{Int,Int},E1,E2,Z1{String}}},
    Ref{R} where {T,S,R<:Union{D2{T,Int},D2{Int,S},E1,E2,Z1{T}}}, true,
    (x, y) -> x <: (Ref{R} where R<:Union{D2{String,Int},D2{Int,Int},E1,E2,Z1{String}}))
let xi(T) = Tuple{Ref{T},Ref{Tuple{T,T}}}, yi(R) = Tuple{Ref{R},Ref{Union{Tuple{S,S} where S<:R,Tuple{S,P} where {S<:R,P<:R}}}}
    add("new: unchanged", "right choices dropped", Tuple{Ref{T},Ref{Tuple{T,T}}} where T,
        Tuple{Ref{R},Ref{Union{Tuple{S,S} where S<:R,Tuple{S,P} where {S<:R,P<:R}}}} where R, true,
        (x, y) -> all(T -> xi(T) <: yi(T), (Int, Real, Any, V, Ref)))
end
let xi(T) = Ref{Tuple{Tuple{T,T},Ref{T},Integer}}, yi(R) = Ref{Union{Tuple{(Tuple{S,S} where S<:R),Ref{R},Int},Tuple{Tuple{R,R},Ref{R},Integer}}}
    add("new: concrete flag", "a failed branch's flag stays", Ref{Tuple{Tuple{T,T},Ref{T},Integer}} where T,
        Ref{Union{Tuple{(Tuple{S,S} where S<:R),Ref{R},Int},Tuple{Tuple{R,R},Ref{R},Integer}}} where R, true,
        (x, y) -> all(T -> xi(T) <: yi(T), (Int, Number, V, Any, Ref)))
end
add("new: 32 members", "a union of 33 against Type{Int}", Type{Int}, Union{(Val{i} for i in 1:31)...,DataType,UnionAll}, true,
    (x, y) -> Type{Int} <: Union{DataType,UnionAll} && Union{DataType,UnionAll} <: y)
let a = Tuple{Vector{T}} where T<:AbstractFloat, b = Tuple{Vector{T} where T<:AbstractFloat}
    add("new: spelling", "S = Vector{<:AbstractFloat}", Ref{a}, Ref{Tuple{S}} where S, true,
        (x, y) -> a == b && b === Tuple{Vector{T} where T<:AbstractFloat})
end
add("new: order", "T<:Union{Int,String} declared inside S", Tuple{T,T,Ref{S}} where {T<:V,S},
    Union{Tuple{Int,Int,Ref},Tuple{String,String,Ref}}, true,
    (x, y) -> all(T -> (Tuple{T,T,Ref{S}} where S) <: y, (Int, String)))
add("diagonal", "Ref{T}, T<:Int, has two values", Ref{T} where T<:Int, Union{Ref{Int},Ref{Union{}}}, true,
    (x, y) -> Ref{Int} <: y && Ref{Union{}} <: y)
add("new: throws", "a type that can't be made", Tuple{(Tuple{Q1{T}} where String<:T<:String)}, Tuple{Tuple{S}} where S, true,
    (x, y) -> !(String <: Integer))                              # no value on the left

word(b) = b === true ? "yes" : b === false ? "no" : string(b)
# The first alternative of model.jl (gives-up.md) with which the model answers right.
const ALTERNATIVES = [(:closed_search,), (:left_numbers,), (:tuple_reps,), (:left_numbers, :tuple_reps), (:lb_shortcut,), (:exit_unchecked,), (:declared_unchecked,),
                      (:lb_shortcut, :exit_unchecked), (:diag_scope,), (:type_leaf,), (:any_length,), (:offset_vars,), (:pointers,),
                      (:meet_opaque,), (:flag_leaks,), (:limit_slow,), (:env_prune,), (:kind_cap,), (:split_inner,), (:whole_vararg,)]
function cure(c)
    for ks in ALTERNATIVES
        foreach(k -> FEATURES[k] = false, ks)
        r = try msub(c.x, c.y) catch err; err isa SubModel.Unsupported ? "refused" : "throws" end
        foreach(k -> FEATURES[k] = true, ks)
        r === c.right && return join(ks, " + ")
        r == "refused" && return string(join(ks, " + "), " (refuses)")
    end
    "none"
end
# What RFC 05's spec says: every switch of PROPOSED off. A length offset, or a type that can't be made, is a give-up.
function proposed(c)
    foreach(k -> FEATURES[k] = false, PROPOSED)
    r = try verdict(c.x, c.y; budget = 1_000_000) catch err; err isa Union{SubModel.Unsupported,TypeError} ? :gave_up : rethrow() end
    foreach(k -> FEATURES[k] = true, PROPOSED)
    r === :gave_up ? "gave up" : (r === :yes) == c.right ? "$r" : "$r (as rc1)"
end
function table()
    println("| Bug | Query | Right | Julia ", VERSION, ONLY_JULIA ? " |" : " | Model | `verdict`, budget 100,000 | Steps | Alternative that is right | RFC 05's spec |")
    println("|---|---|---|---|", ONLY_JULIA ? "" : "---|---|---|---|---|")
    n = 0
    for c in CASES
        if !c.check(c.x, c.y)          # an older version can disagree about a value the check uses
            ONLY_JULIA || error("the check of $(c.bug), $(c.label), failed")
            println("| $(c.bug) | $(c.label) | the check fails here | |")
            continue
        end
        j = try c.x <: c.y catch err; string("throws ", typeof(err)) end
        n += j != c.right
        row = [c.bug, c.label, word(c.right), word(j) * (j == c.right ? "" : " (wrong)")]
        if !ONLY_JULIA
            m = try msub(c.x, c.y) catch err; err isa SubModel.Unsupported ? "refused" : string("throws ", typeof(err)) end
            v = try verdict(c.x, c.y) catch err; string("throws ", typeof(err)) end
            append!(row, [word(m), string(v), string(STEPS[]), j == c.right ? "" : cure(c), proposed(c)])
        end
        println("| ", join(row, " | "), " |")
    end
    println("\n", length(CASES), " queries, ", n, " answered wrong by Julia ", VERSION)
end
abspath(PROGRAM_FILE) == @__FILE__() && table()
