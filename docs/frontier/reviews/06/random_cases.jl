# A held-out test: random comprehension bodies over the same expression language, generated with a
# fixed seed AFTER both models were written. Neither model was changed for them.
#
#   julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/random_cases.jl [LABEL]
#   julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/random_cases.jl wide [N] [SEED]
#
# - With no argument: the review's 200 cases (seed 20261223) against the reference, in the default
#   mode only. Writes `random_corpus.txt`, `random_results.tsv` and `random_summary.txt`.
# - With a LABEL (follow-up item 2): the same 200 cases against the reference `JULIA` names, in the
#   default mode and under `--compile=min`. Writes `versions/LABEL/random_results.tsv` and
#   `versions/LABEL/random_summary.txt`.
# - `wide` (follow-up item 3): N cases (default 1200, seed 20261224) over a wider language: the
#   corpus's groups C and D (`map`, broadcast, filters, `Set`, `unique`, a direct `promote_op`,
#   `findmax` over dims on an empty matrix) and user functions of two arguments, called with
#   union-typed arguments. Writes `wide_corpus.txt`, `wide_results.tsv` and `wide_summary.txt`.
#   The generator was committed before its first reference run, and `model_fixed.jl` is unchanged.
#
# `JULIA` is the reference command; it defaults to juliaup's `julia +1.14.0-rc1`. The driver itself
# runs on 1.14.0-rc1, so the models and the cases are the same whichever reference it runs.

using Random
include("model.jl")
include("model_fixed.jl")

const JULIA = split(get(ENV, "JULIA", joinpath(homedir(), ".juliaup", "bin", "julia") * " +1.14.0-rc1"))
# The reference's version, which the summaries name (not its command, a path on this machine).
reference_version() = readchomp(`$JULIA --startup-file=no -e "print(VERSION)"`)
const HERE = @__DIR__

VERSION == v"1.14.0-rc1" || @warn "the driver isn't running on 1.14.0-rc1" VERSION

const LEAVES = Any[0, 1, 2, 1.5, true, false, nothing]
const TYPES = Any[Int64, Float64, Bool, Nothing]
const SIGS = Any[Int64, Float64, Bool, Nothing, Any]

# ---- the review's generator (unchanged, so that seed 20261223 gives the same 200 cases)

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

# ---- the wider generator (follow-up item 3)

# `rexpr` with calls of an `arity`-argument `f`, and parameters `a1`..`a<arity>` in method bodies.
function wexpr(rng, d, arity; inparam = false)
    x() = inparam ? P(rand(rng, 1:arity)) : X()
    sub(dd) = wexpr(rng, dd, arity; inparam)
    if d == 0
        return rand(rng) < 0.5 ? x() : Lit(rand(rng, LEAVES))
    end
    r = rand(rng)
    r < 0.12 && return x()
    r < 0.20 && return Lit(rand(rng, LEAVES))
    r < 0.38 && return Op(rand(rng, [:+, :-, :*, :/]), E[sub(d - 1), sub(d - 1)])
    r < 0.45 && return Op(rand(rng, [:>, :(==)]), E[sub(d - 1), sub(d - 1)])
    if r < 0.63
        c = rand(rng) < 0.5 ? Op(:>, E[sub(d - 1), Lit(0)]) :
            rand(rng) < 0.8 ? Op(:isa, E[sub(d - 1), TypeLit(rand(rng, TYPES))]) :
            Lit(rand(rng, [true, false]))
        return If(c, sub(d - 1), sub(d - 1))
    end
    r < 0.72 && return Tup(E[sub(d - 1) for _ in 1:rand(rng, 1:2)])
    r < 0.75 && return Op(:neg, E[sub(d - 1)])
    r < 0.78 && return AnyOf(sub(d - 1))
    r < 0.80 && return Err()
    r < 0.82 && return Op(:typeof, E[sub(d - 1)])
    r < 0.84 && return Op(:ifelse, E[Op(:>, E[x(), Lit(0)]), sub(d - 1), sub(d - 1)])
    inparam && return x()
    return Call(:f, E[warg(rng, d - 1, arity) for _ in 1:arity])
end

# A call argument: half the time a branch between two leaves, so that two-argument calls often get
# two union-typed arguments.
function warg(rng, d, arity)
    rand(rng) < 0.5 || return wexpr(rng, d, arity)
    a, b = rand(rng, LEAVES), rand(rng, LEAVES)
    If(Op(:>, E[X(), Lit(rand(rng, 0:2))]), rand(rng) < 0.5 ? X() : Lit(a), Lit(b))
end

const WIDE_FORMS = [(:comp, 25), (:map, 10), (:bcast, 15), (:filter, 15), (:set, 5), (:unique, 5),
                    (:promote_op, 15), (:findmax, 10)]
const SIGS_CONCRETE = Any[Int64, Float64, Bool, Nothing]

function pickform(rng)
    r = rand(rng, 1:sum(last, WIDE_FORMS))
    for (f, w) in WIDE_FORMS
        r <= w && return f
        r -= w
    end
end

function wcase(rng, i)
    arity = rand(rng, 1:2)
    body = wexpr(rng, rand(rng, 1:3), arity)
    form = pickform(rng)
    pred = nothing
    if form === :filter || form === :unique
        # a predicate must be able to be Bool; keep the shapes the corpus has
        p = wexpr(rng, rand(rng, 1:2), arity)
        pred = rand(rng) < 0.5 ? Op(:>, E[p, Lit(0)]) : Op(:isa, E[p, TypeLit(rand(rng, TYPES))])
    end
    funs = UFun[]
    if occursin("f(", sprint(print, jl(body))) || (pred !== nothing && occursin("f(", sprint(print, jl(pred))))
        if arity == 1
            sigs = shuffle(rng, SIGS)[1:rand(rng, 1:4)]
            if Any in sigs && length(sigs) > 1
                filter!(!=(Any), sigs)
            end
            sigs = Any[Any[s] for s in sigs]
        elseif rand(rng) < 0.15
            sigs = Any[Any[Any, Any]]                 # one untyped method, alone
        else
            pairs = shuffle(rng, vec([Any[a, b] for a in SIGS_CONCRETE, b in SIGS_CONCRETE]))
            sigs = pairs[1:rand(rng, 1:4)]
        end
        push!(funs, UFun(:f, [Method_(s, wexpr(rng, rand(rng, 0:1), arity; inparam = true)) for s in sigs]))
    end
    inp, T = rand(rng, [("Int[]", Int64), ("Float64[]", Float64), ("Bool[]", Bool)])
    Case(id = "W-$(lpad(i, 4, '0'))", group = "W", form = form, input = inp, eltype = T, body = body,
         pred = pred, funs = funs, kind = form in (:promote_op, :findmax) ? :promote_op : :default_eltype)
end

# The source of a wide case: two forms `cases.jl` doesn't have, else `program`.
function wprogram(c::Case)
    c.form in (:promote_op, :findmax) || return program(c)
    io = IOBuffer()
    for f in c.funs, m in f.methods
        println(io, jl(m, f.name))
    end
    T = c.eltype
    if c.form === :promote_op
        println(io, "println(Base.promote_op(x -> $(jl(c.body)), $T))")
    else
        println(io, "println(findmax(x -> $(jl(c.body)), zeros($T, 2, 0); dims = 1)[1])")
    end
    String(take!(io))
end

# Each model's predicted output. A promote_op site takes the body's raw type (each model's rule for
# such sites: no `promote_typejoin_union`, no generator tuple); the other forms are each model's own.
function wide_answer_fixed(c::Case)
    c.form in (:promote_op, :findmax) || return predicted_output(c, stage1_fixed(c))
    t = fty(c.body, FEnv(c))
    isrefuse(t) && return REFUSE
    u = widen(t)
    c.form === :promote_op ? sprint(print, u) : sprint(print, Matrix{u}(undef, 1, 0))
end
function wide_answer_as_written(c::Case)
    c.form in (:promote_op, :findmax) || return predicted_output(c, stage1(c))
    t = ty(c.body, Env(c))
    t === REFUSE && return REFUSE
    c.form === :promote_op ? sprint(print, t) : sprint(print, Matrix{t}(undef, 1, 0))
end

# ---- running the reference

function reference(src, dir, id; mode = String[])
    path = joinpath(dir, id * ".jl"); write(path, src)
    cmd = `nice -n 19 taskset -c 16-31 $JULIA --startup-file=no --history-file=no $mode $path`
    out = IOBuffer(); err = IOBuffer()
    success(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    s = rstrip(String(take!(out))); e = String(take!(err))
    isempty(e) ? s : s * "  [stderr: " * first(split(e, '\n')) * "]"
end

oneline(s) = s === REFUSE ? "none" : replace(string(s), '\n' => " | ")

function main_review(label)
    n = 200
    rng = MersenneTwister(20261223)
    cases = [rcase(rng, i) for i in 1:n]
    dir = mktempdir()
    modes = label === nothing ? [String[]] : [String[], ["--compile=min"]]
    rows = asyncmap(cases; ntasks = 4) do c
        src = program(c)
        refs = [reference(src, dir, c.id * "-" * string(k); mode = m) for (k, m) in enumerate(modes)]
        (; c, src, def = refs[1], mn = length(refs) > 1 ? refs[2] : "",
           lit = predicted_output(c, stage1(c)), fix = predicted_output(c, stage1_fixed(c)))
    end
    verdict(r, p) = p === REFUSE ? "refused" : p == r.def ? "match" : "DIFFERS"
    outdir = label === nothing ? HERE : joinpath(HERE, "versions", label)
    mkpath(outdir)
    if label === nothing
        open(joinpath(outdir, "random_corpus.txt"), "w") do io
            for r in rows; println(io, "## ", r.c.id); println(io, r.src); end
        end
    end
    open(joinpath(outdir, "random_results.tsv"), "w") do io
        if label === nothing
            println(io, "id\tjulia_default\tstage1_as_written\tverdict_as_written\tstage1_fixed\tverdict_fixed")
        else
            println(io, "id\tjulia_default\tjulia_compile_min\tstage1_as_written\tverdict_as_written\tstage1_fixed\tverdict_fixed")
        end
        for r in rows
            refs = label === nothing ? [r.def] : [r.def, r.mn]
            println(io, join([r.c.id; oneline.(refs); oneline(r.lit); verdict(r, r.lit); oneline(r.fix); verdict(r, r.fix)], '\t'))
        end
    end
    open(joinpath(outdir, "random_summary.txt"), "w") do io
        println(io, "random cases: $n (seed 20261223), none a control",
                label === nothing ? "" : "; reference: Julia $(reference_version())")
        errs = count(r -> occursin("[stderr", r.def), rows)
        println(io, "cases whose reference run wrote to stderr: $errs")
        label === nothing || println(io, "default and --compile=min agree: $(count(r -> r.def == r.mn, rows)) of $n")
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
    print(read(joinpath(outdir, "random_summary.txt"), String))
end

# A model that throws on a case (it shouldn't) is recorded as `model-error`, not as a refusal.
safe(f, c) = try f(c) catch; :error end

function main_wide(n, seed; dry = false)
    rng = MersenneTwister(seed)
    cases = [wcase(rng, i) for i in 1:n]
    if dry   # no reference run: the cases and the models' answers, to check the generator
        for c in cases[1:min(end, 12)]
            println("## ", c.id, " (", c.form, ")\n", wprogram(c), "   fixed: ", safe(wide_answer_fixed, c))
        end
        println("model errors: ", count(c -> safe(wide_answer_fixed, c) === :error || safe(wide_answer_as_written, c) === :error, cases))
        return
    end
    dir = mktempdir()
    rows = asyncmap(cases; ntasks = 4) do c
        src = wprogram(c)
        (; c, src, def = reference(src, dir, c.id),
           lit = safe(wide_answer_as_written, c), fix = safe(wide_answer_fixed, c))
    end
    verdict(r, p) = p === :error ? "model-error" : p === REFUSE ? "refused" : p == r.def ? "match" : "DIFFERS"
    open(joinpath(HERE, "wide_corpus.txt"), "w") do io
        for r in rows; println(io, "## ", r.c.id, "  (", r.c.form, ")"); println(io, r.src); end
    end
    open(joinpath(HERE, "wide_results.tsv"), "w") do io
        println(io, "id\tform\tjulia_default\tstage1_as_written\tverdict_as_written\tstage1_fixed\tverdict_fixed")
        for r in rows
            println(io, join([r.c.id, string(r.c.form), oneline(r.def), oneline(r.lit), verdict(r, r.lit),
                              oneline(r.fix), verdict(r, r.fix)], '\t'))
        end
    end
    open(joinpath(HERE, "wide_summary.txt"), "w") do io
        println(io, "wide random cases: $n (seed $seed); reference: Julia $(reference_version())")
        println(io, "cases whose reference run wrote to stderr: $(count(r -> occursin("[stderr", r.def), rows))")
        println(io, "by form: ", join(["$f $(count(r -> r.c.form === f, rows))" for (f, _) in WIDE_FORMS], ", "))
        println(io, "two-argument user functions: $(count(r -> any(f -> length(f.methods[1].sig) == 2, r.c.funs), rows))")
        for (name, f) in (("stage 1 as written", r -> r.lit), ("stage 1 fixed", r -> r.fix))
            vs = [verdict(r, f(r)) for r in rows]
            println(io, "\n$name: match $(count(==("match"), vs)), DIFFERS $(count(==("DIFFERS"), vs)), refused $(count(==("refused"), vs)), model-error $(count(==("model-error"), vs))")
            for (form, _) in WIDE_FORMS
                fv = [verdict(r, f(r)) for r in rows if r.c.form === form]
                println(io, "  $form: $(count(==("match"), fv))/$(count(==("DIFFERS"), fv))/$(count(==("refused"), fv))")
            end
            name == "stage 1 fixed" || continue
            for r in rows
                verdict(r, f(r)) == "DIFFERS" || continue
                println(io, "  DIFFERS $(r.c.id) ($(r.c.form)): julia $(r.def), model $(f(r))")
                println(io, "    ", replace(strip(r.src), "\n" => "\n    "))
            end
        end
    end
    print(read(joinpath(HERE, "wide_summary.txt"), String)[1:min(end, 6000)])
end

if isempty(ARGS)
    main_review(nothing)
elseif ARGS[1] in ("wide", "wide-dry")
    main_wide(length(ARGS) > 1 ? parse(Int, ARGS[2]) : 1200, length(ARGS) > 2 ? parse(Int, ARGS[3]) : 20261224;
              dry = ARGS[1] == "wide-dry")
else
    main_review(ARGS[1])
end
