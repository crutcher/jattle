# A held-out test: random comprehension bodies over the same expression language, generated with a
# fixed seed AFTER both models were written. Neither model was changed for them.
#
#   ~/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/random_cases.jl
#
# Writes `random_corpus.txt`, `random_results.tsv` and `random_summary.txt`.

using Random
include("model.jl")
include("model_fixed.jl")

const JULIA = joinpath(homedir(), ".juliaup", "bin", "julia")
const HERE = @__DIR__

const LEAVES = Any[0, 1, 2, 1.5, true, false, nothing]
const TYPES = Any[Int64, Float64, Bool, Nothing]
const SIGS = Any[Int64, Float64, Bool, Nothing, Any]

function rexpr(rng, d; inparam = false)
    x() = inparam ? P(1) : X()
    if d == 0
        return rand(rng) < 0.5 ? x() : Lit(rand(rng, LEAVES))
    end
    r = rand(rng)
    r < 0.12 && return x()
    r < 0.20 && return Lit(rand(rng, LEAVES))
    r < 0.40 && return Op(rand(rng, [:+, :-, :*, :/]), E[rexpr(rng, d - 1; inparam), rexpr(rng, d - 1; inparam)])
    r < 0.47 && return Op(rand(rng, [:>, :(==)]), E[rexpr(rng, d - 1; inparam), rexpr(rng, d - 1; inparam)])
    if r < 0.67
        c = rand(rng) < 0.5 ? Op(:>, E[rexpr(rng, d - 1; inparam), Lit(0)]) :
            rand(rng) < 0.8 ? Op(:isa, E[rexpr(rng, d - 1; inparam), TypeLit(rand(rng, TYPES))]) :
            Lit(rand(rng, [true, false]))
        return If(c, rexpr(rng, d - 1; inparam), rexpr(rng, d - 1; inparam))
    end
    r < 0.77 && return Tup(E[rexpr(rng, d - 1; inparam) for _ in 1:rand(rng, 1:2)])
    r < 0.80 && return Op(:neg, E[rexpr(rng, d - 1; inparam)])
    r < 0.83 && return AnyOf(rexpr(rng, d - 1; inparam))
    r < 0.85 && return Err()
    r < 0.87 && return Op(:typeof, E[rexpr(rng, d - 1; inparam)])
    r < 0.89 && return Op(:ifelse, E[Op(:>, E[x(), Lit(0)]), rexpr(rng, d - 1; inparam), rexpr(rng, d - 1; inparam)])
    inparam && return x()
    return Call(:f, E[rexpr(rng, d - 1)])
end

function rcase(rng, i)
    body = rexpr(rng, rand(rng, 1:3))
    funs = UFun[]
    if occursin("f(", sprint(print, jl(body)))
        sigs = shuffle(rng, SIGS)[1:rand(rng, 1:4)]
        # an untyped method together with typed ones is ambiguous for the models' "most specific"
        # rule only when several typed ones also apply; keep Any alone or absent
        if Any in sigs && length(sigs) > 1
            filter!(!=(Any), sigs)
        end
        push!(funs, UFun(:f, [Method_(Any[s], rexpr(rng, rand(rng, 0:1); inparam = true)) for s in sigs]))
    end
    inp, T = rand(rng, [("Int[]", Int64), ("Float64[]", Float64), ("Bool[]", Bool)])
    Case(id = "R-$(lpad(i, 3, '0'))", group = "R", input = inp, eltype = T, body = body, funs = funs)
end

function reference(src, dir, id)
    path = joinpath(dir, id * ".jl"); write(path, src)
    cmd = `nice -n 19 taskset -c 16-31 $JULIA +1.14.0-rc1 --startup-file=no --history-file=no $path`
    out = IOBuffer(); err = IOBuffer()
    success(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    s = rstrip(String(take!(out))); e = String(take!(err))
    isempty(e) ? s : s * "  [stderr: " * first(split(e, '\n')) * "]"
end

function main(n = 200)
    rng = MersenneTwister(20261223)
    cases = [rcase(rng, i) for i in 1:n]
    dir = mktempdir()
    rows = asyncmap(cases; ntasks = 4) do c
        src = program(c)
        (; c, src, def = reference(src, dir, c.id),
           lit = predicted_output(c, stage1(c)), fix = predicted_output(c, stage1_fixed(c)))
    end
    verdict(r, p) = p === REFUSE ? "refused" : p == r.def ? "match" : "DIFFERS"
    open(joinpath(HERE, "random_corpus.txt"), "w") do io
        for r in rows; println(io, "## ", r.c.id); println(io, r.src); end
    end
    open(joinpath(HERE, "random_results.tsv"), "w") do io
        println(io, "id\tjulia_default\tstage1_as_written\tverdict_as_written\tstage1_fixed\tverdict_fixed")
        sh(p) = p === REFUSE ? "none" : string(p)
        for r in rows
            println(io, join([r.c.id, r.def, sh(r.lit), verdict(r, r.lit), sh(r.fix), verdict(r, r.fix)], '\t'))
        end
    end
    open(joinpath(HERE, "random_summary.txt"), "w") do io
        println(io, "random cases: $n (seed 20261223), none a control")
        errs = count(r -> occursin("[stderr", r.def), rows)
        println(io, "cases whose reference run wrote to stderr: $errs")
        for (name, f) in (("stage 1 as written", r -> r.lit), ("stage 1 fixed", r -> r.fix))
            vs = [verdict(r, f(r)) for r in rows]
            println(io, "\n$name: match $(count(==("match"), vs)), DIFFERS $(count(==("DIFFERS"), vs)), refused $(count(==("refused"), vs))")
            for r in rows
                verdict(r, f(r)) == "DIFFERS" || continue
                println(io, "  DIFFERS $(r.c.id): julia $(r.def), model $(f(r))")
                println(io, "    ", replace(strip(r.src), "\n" => "\n    "))
            end
        end
    end
    print(read(joinpath(HERE, "random_summary.txt"), String))
end

main()
