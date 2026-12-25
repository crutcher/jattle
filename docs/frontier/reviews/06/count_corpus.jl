# Run `counter.jl` over a corpus (RFC 06, Follow-up work item 1). Each program runs in a fresh
# reference process with the counter loaded first (`-L`).
#
#   julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/count_corpus.jl cases
#   julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/count_corpus.jl tests
#   JULIA_SRC=PATH julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/count_corpus.jl manual
#
# - `JULIA` is the reference command; it defaults to juliaup's `julia +1.14.0-rc1`.
# - `JULIA_SRC` is a Julia git checkout. `manual` reads the manual at tag v1.14.0-rc1 from it.
#
# Writes `count/CORPUS.tsv` (one row per program and per counted result) and, for `cases`,
# `count/cases_check.txt`. `count_summary.jl` turns the rows into shares.

const HERE = @__DIR__
const OUTDIR = joinpath(HERE, "count")
const COUNTER = joinpath(HERE, "counter.jl")
const JULIA = split(get(ENV, "JULIA", joinpath(homedir(), ".juliaup", "bin", "julia") * " +1.14.0-rc1"))
const TAG = "v1.14.0-rc1"

VERSION == v"1.14.0-rc1" || @warn "the driver isn't running on 1.14.0-rc1" VERSION

function runref(path, env; log = nothing)
    cmd = `nice -n 19 taskset -c 16-31 $JULIA --startup-file=no --history-file=no -L $COUNTER $path`
    out = IOBuffer(); err = IOBuffer()
    ok = success(pipeline(ignorestatus(setenv(cmd, merge(copy(ENV), env))); stdout = out, stderr = err))
    o = String(take!(out)); e = String(take!(err))
    log === nothing || write(log, o, "\n---- stderr\n", e)
    (rstrip(o), e)
end

readrows(path) = isfile(path) ? [split(l, '\t') for l in eachline(path)] : Vector{SubString{String}}[]

# Identical rows of one program merged, in order of first appearance, the number of copies as a last
# field `n=K` when K > 1 (one doctest makes the same result 100,000 times). Rows already merged keep
# their count.
function compact(path)
    counts = Dict{Vector{String},Int}(); order = Vector{String}[]
    for r in readrows(path)
        n = startswith(r[end], "n=") ? parse(Int, r[end][3:end]) : 1
        k = String.(startswith(r[end], "n=") ? r[1:end-1] : r)
        haskey(counts, k) || push!(order, k)
        counts[k] = get(counts, k, 0) + n
    end
    open(path, "w") do io
        for k in order
            println(io, join(counts[k] > 1 ? [k; "n=$(counts[k])"] : k, '\t'))
        end
    end
end

# ---- the review's 152 cases: the counter's check

include(joinpath(HERE, "cases.jl"))

function run_cases()
    cases = all_cases()
    expect = Dict(String(r[1]) => String(r[4]) for r in readrows(joinpath(HERE, "results.tsv"))[2:end] if length(r) >= 4)
    dir = mktempdir()
    out = joinpath(OUTDIR, "cases.tsv"); rm(out; force = true)
    rows = asyncmap(cases; ntasks = 4) do c
        path = joinpath(dir, c.id * ".jl"); write(path, program(c))
        tsv = joinpath(dir, c.id * ".tsv")
        o, e = runref(path, Dict("COUNT_OUT" => tsv, "COUNT_PROGRAM" => c.id))
        s = isempty(e) ? o : o * "  [stderr: " * first(split(e, '\n')) * "]"
        (; c, same = replace(s, '\n' => " | ") == expect[c.id], recs = readrows(tsv))
    end
    open(out, "w") do io
        for r in rows, rec in r.recs
            println(io, join(rec, '\t'))
        end
    end
    # What the RFC says: every non-control case reaches inference in a way stage 0 refuses (an empty
    # result at an inference site, or a promote_op site), except `map(T, ...)`, which takes `T`
    # without inference. Controls reach nothing stage 0 refuses.
    open(joinpath(OUTDIR, "cases_check.txt"), "w") do io
        println(io, "cases: $(length(rows)); output unchanged with the counter loaded: ",
                count(r -> r.same, rows))
        for r in rows
            r.same || println(io, "  OUTPUT CHANGED: ", r.c.id)
        end
        bad = 0
        for r in rows
            res = [x for x in r.recs if x[1] == "result" || x[1] == "consult"]
            refused = [x for x in res if stage0_refuses(x)]
            want = r.c.kind === :control ? false : r.c.form === :maptype ? false : true
            got = !isempty(refused)
            if want != got
                bad += 1
                println(io, "  DISAGREES ", r.c.id, ": RFC says ", want ? "refused" : "answered",
                        ", counter says ", got ? "refused" : "answered")
                for x in res
                    println(io, "      ", join(x[3:end], "  "))
                end
            end
        end
        println(io, "cases where the counter disagrees with the RFC: $bad")
        println(io, "\nper case (site, consulted, empty, element type, entry):")
        for r in rows
            println(io, r.c.id, r.c.kind === :control ? "  (control)" : "")
            for x in r.recs
                x[1] == "program" && continue
                println(io, "    ", x[1], "  ", join(x[3:end], "  "))
            end
        end
    end
    print(read(joinpath(OUTDIR, "cases_check.txt"), String)[1:min(end, 4000)])
end

# Stage 0's verdict on one record: a promote_op site always refuses; a collection site refuses an
# empty result whose element type came from `_return_type`.
function stage0_refuses(x)
    site, consulted, empty = x[3], x[4] == "true", x[5]
    x[1] == "consult" && return printed_consult(site)
    (site == "accumulate" || startswith(site, "promote_op")) && return true
    consulted && empty == "true"
end
# Consultations outside the hooked sites. These lines' answers aren't printed (RFC 06 Evidence):
# `join`'s size hint, `allunique`'s set, the state of `Iterators.product`.
printed_consult(site) = !any(s -> occursin(s, site), ("io.jl:359", "set.jl:526", "iterators.jl:1223"))

# ---- rc1's own tests for arrays, iteration, strings and collections

const TEST_FILES = ["arrayops", "iterators", "functional", "strings/basic", "strings/util", "sets",
                    "dict", "tuple", "reduce", "char", "sorting", "broadcast"]

function run_tests(files = TEST_FILES)
    testdir = joinpath(Sys.BINDIR, "..", "share", "julia", "test")
    dir = mktempdir()
    out = joinpath(OUTDIR, "tests.tsv")
    # rerunning some files replaces only their rows
    keep = [r for r in readrows(out) if !any(n -> startswith(r[2], "T:" * n * " |"), files)]
    open(out, "w") do io
        foreach(r -> println(io, join(r, '\t')), keep)
    end
    # each file's output, for reading failures; not kept with the counts
    logs = joinpath(tempdir(), "rfc06_tests_logs"); mkpath(logs)
    asyncmap(files; ntasks = 3) do name
        path = abspath(joinpath(testdir, name * ".jl"))
        runner = joinpath(dir, "run_" * replace(name, '/' => '_') * ".jl")
        write(runner, """
            using Test, Random
            @testset $(repr(name)) begin
                # a module made as rc1's test/testdefs.jl makes it: `Module()` would parse the file
                # as Julia 1.13, and the tests use 1.14's syntax (`+%`)
                m = @eval(Main, module CountTest end)
                Core.eval(m, :(using Test, Random))
                Base.include(m, $(repr(path)))
            end
            """)
        tsv = joinpath(dir, replace(name, '/' => '_') * ".tsv")
        t = @elapsed open(joinpath(logs, replace(name, '/' => '_') * ".log"), "w") do log
            runref(runner, Dict("COUNT_OUT" => tsv, "COUNT_PROGRAM" => "T:" * name, "COUNT_TEST" => "1",
                                "COUNT_TEST_DEPTH" => "1", "COUNT_HARNESS" => runner); log)
        end
        @info "test file done" name seconds = round(Int, t)
        open(out, "a") do io
            for rec in readrows(tsv)
                println(io, join(rec, '\t'))
            end
        end
    end
    compact(out)
end

# ---- the manual's doctests

const MANUAL_PAGES = ["arrays", "strings", "functions", "control-flow", "mathematical-operations",
    "integers-and-floating-point-numbers", "complex-and-rational-numbers", "conversion-and-promotion",
    "types", "methods", "constructors", "interfaces", "missing", "variables", "variables-and-scoping",
    "performance-tips", "style-guide", "faq", "noteworthy-differences"]

# The doctest programs of one page: (name, inputs). Blocks with the same name share a module, as
# Documenter runs them; each unnamed block is a program of its own.
function doctests(text::String)
    progs = Pair{String,Vector{String}}[]
    lines = split(text, '\n')
    i = 1; n = 0
    while i <= length(lines)
        m = match(r"^```jldoctest\s*([^;\s]*)", lines[i])
        if m === nothing
            i += 1; continue
        end
        j = i + 1
        while j <= length(lines) && !startswith(lines[j], "```")
            j += 1
        end
        body = lines[i+1:j-1]
        inputs = String[]
        if any(l -> startswith(l, "julia> "), body)
            k = 1
            while k <= length(body)
                if startswith(body[k], "julia> ")
                    src = [body[k][8:end]]
                    k += 1
                    while k <= length(body) && startswith(body[k], "       ")
                        push!(src, body[k][8:end]); k += 1
                    end
                    push!(inputs, join(src, '\n'))
                else
                    k += 1
                end
            end
        else
            o = findfirst(l -> strip(l) == "# output", body)
            push!(inputs, join(body[1:(o === nothing ? end : o - 1)], '\n'))
        end
        n += 1
        name = isempty(m.captures[1]) ? string(n) : String(m.captures[1])
        k = findfirst(p -> p.first == name, progs)
        k === nothing ? push!(progs, name => inputs) : append!(progs[k].second, inputs)
        i = j + 1
    end
    progs
end

function run_manual(pages = MANUAL_PAGES)
    src = get(ENV, "JULIA_SRC", "")
    isempty(src) && error("set JULIA_SRC to a Julia git checkout")
    dir = mktempdir()
    out = joinpath(OUTDIR, "manual.tsv"); rm(out; force = true)
    corpus = open(joinpath(OUTDIR, "manual_corpus.txt"), "w")
    jobs = map(pages) do page
        text = read(`git -C $src show $TAG:doc/src/manual/$page.md`, String)
        progs = doctests(text)
        for (name, inputs) in progs
            println(corpus, "## M:$page:$name")
            foreach(s -> println(corpus, s), inputs)
        end
        runner = joinpath(dir, "run_$page.jl")
        write(runner, """
            import REPL
            const PROGS = $(repr(progs))
            for (name, inputs) in PROGS
                id = $(repr("M:" * page * ":")) * name
                RC06.PROGRAM[] = id
                RC06.emit("program", id)
                # made as rc1's test/testdefs.jl makes a module: `Module()` parses as Julia 1.13
                mod = Core.eval(Main, :(module Doctest end))
                for src in inputs
                    try
                        redirect_stdout(devnull) do
                            include_string(REPL.softscope, mod, src, "/doctest/$page/" * name)
                        end
                    catch
                        RC06.emit("error", id)
                    end
                end
            end
            """)
        (page, runner)
    end
    close(corpus)
    asyncmap(jobs; ntasks = 3) do (page, runner)
        tsv = joinpath(dir, page * ".tsv")
        runref(runner, Dict("COUNT_OUT" => tsv, "COUNT_PROGRAM" => "M:$page:(setup)", "COUNT_HARNESS" => runner))
        open(out, "a") do io
            for rec in readrows(tsv)
                println(io, join(rec, '\t'))
            end
        end
    end
    compact(out)
end

function main(args)
    mkpath(OUTDIR)
    what = isempty(args) ? "cases" : args[1]
    what == "cases" ? run_cases() :
    what == "tests" ? run_tests(length(args) > 1 ? args[2:end] : TEST_FILES) :
    what == "manual" ? run_manual(length(args) > 1 ? args[2:end] : MANUAL_PAGES) :
    what == "compact" ? foreach(f -> compact(joinpath(OUTDIR, f * ".tsv")), args[2:end]) :
    error("cases, tests, manual or compact")
end

abspath(PROGRAM_FILE) == @__FILE__() && main(ARGS)
