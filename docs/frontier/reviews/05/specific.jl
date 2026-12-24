# How are pairs of real methods ordered: by `<:` alone, or by the further rules of `jl_type_morespecific`? (RFC 05, item 9)
#   julia +1.14.0-rc1 -O1 --startup-file=no specific.jl [k/n]
# Every unordered pair of methods of one function, from a session with every standard library.
for l in readdir(Sys.STDLIB); try Core.eval(Main, Meta.parse("import $l")) catch; end; end
Base.Experimental.@compiler_options compile=min optimize=0 infer=false
function main()
    k, n = isempty(ARGS) ? (1, 1) : parse.(Int, split(ARGS[1], '/'))
    by = Dict{Any,Vector{Any}}()
    Base.visit(Core.methodtable) do m
        push!(get!(by, Base.unwrap_unionall(m.sig).parameters[1], Any[]), m.sig)
    end
    c = Dict{String,Int}(); ex = Dict{String,Vector{String}}(); pairs = 0; turn = 0
    for f in sort!(collect(keys(by)); by = string), (i, a) in enumerate(by[f])
        (turn += 1; mod1(turn, n) == k) || continue
        for b in by[f][i+1:end]
            pairs += 1
            ab, ba = a <: b, b <: a
            vars = a isa UnionAll || b isa UnionAll
            key = if ab || ba; "by <:"
            else
                m, w = Base.morespecific(a, b), Base.morespecific(b, a)
                meets = typeintersect(a, b) !== Union{}
                string(m || w ? "by the further rules" : "not ordered", meets ? ", some call fits both" : ", no call fits both")
            end
            key = string(key, vars ? ", with variables" : ", no variables"); c[key] = get(c, key, 0) + 1
            startswith(key, "by the further rules, some call") && push!(get!(ex, key, String[]), "$a   $(Base.morespecific(a, b) ? "before" : "after")   $b")
        end
    end
    println("RESULT ", pairs)
    for q in sort!(collect(keys(c))); println("  ", q, ": ", c[q]); end
    for (q, e) in ex; foreach(s -> println("    e.g. ", s), first(sort!(e; by = length), 4)); end
end
main()
