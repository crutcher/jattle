# Run RFC 06's probe corpus: each case in a fresh reference process, under the default mode and under
# `--compile=min`, then compare with the stage 1 model.
#
#   julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/run.jl [LABEL]
#
# `JULIA` is the reference command; it defaults to juliaup's `julia +1.14.0-rc1`. The driver itself
# runs on 1.14.0-rc1, so the models' answers are the same whichever reference it runs.
#
# With no LABEL, writes `corpus.txt` (every program), `results.tsv` and `summary.txt` next to this
# file. With a LABEL (follow-up item 2: another Julia version), writes `versions/LABEL/results.tsv`
# and `versions/LABEL/summary.txt`.

include("model.jl")
if isfile(joinpath(@__DIR__, "model_fixed.jl"))
    include("model_fixed.jl")
else
    stage1_fixed(c) = REFUSE      # before the fixed model exists
end

const JULIA = split(get(ENV, "JULIA", joinpath(homedir(), ".juliaup", "bin", "julia") * " +1.14.0-rc1"))
# The reference's version, which the summaries name (not its command, a path on this machine).
reference_version() = readchomp(`$JULIA --startup-file=no -e "print(VERSION)"`)
const HERE = @__DIR__
const LABEL = isempty(ARGS) ? nothing : ARGS[1]
const OUT = LABEL === nothing ? HERE : joinpath(HERE, "versions", LABEL)

VERSION == v"1.14.0-rc1" || @warn "the driver isn't running on 1.14.0-rc1" VERSION

function reference(src::String, dir::String, id::String, mode::Vector{String})
    path = joinpath(dir, id * ".jl")
    write(path, src)
    cmd = `nice -n 19 taskset -c 16-31 $JULIA --startup-file=no --history-file=no $mode $path`
    out = IOBuffer(); err = IOBuffer()
    ok = success(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    s = rstrip(String(take!(out)))
    e = String(take!(err))
    isempty(e) ? s : s * "  [stderr: " * first(split(e, '\n')) * "]"
end

function main()
    cases = all_cases()
    dir = mktempdir()
    rows = asyncmap(cases; ntasks = 4) do c
        src = program(c)
        def = reference(src, dir, c.id * "-default", String[])
        mn = reference(src, dir, c.id * "-min", ["--compile=min"])
        lit = predicted_output(c, stage1(c))
        fix = predicted_output(c, stage1_fixed(c))
        (; c, src, def, mn, lit, fix)
    end
    verdict(r, pred) = pred === :control ? "control" :
                       pred === REFUSE ? "refused" :
                       pred == r.def ? "match" : "DIFFERS"
    mkpath(OUT)
    LABEL === nothing && open(joinpath(HERE, "corpus.txt"), "w") do io
        for r in rows
            println(io, "## ", r.c.id, isempty(r.c.note) ? "" : "  ($(r.c.note))")
            println(io, r.src)
        end
    end
    open(joinpath(OUT, "results.tsv"), "w") do io
        println(io, join(["id", "group", "kind", "julia_default", "julia_compile_min", "modes_agree",
                          "stage1_as_written", "verdict_as_written", "stage1_fixed", "verdict_fixed"], '\t'))
        for r in rows
            show_(p) = p === REFUSE ? "none" : p === :control ? "-" : replace(string(p), '\n' => " | ")
            println(io, join([r.c.id, r.c.group, string(r.c.kind), replace(r.def, '\n' => " | "),
                              replace(r.mn, '\n' => " | "), string(r.def == r.mn),
                              show_(r.lit), verdict(r, r.lit), show_(r.fix), verdict(r, r.fix)], '\t'))
        end
    end
    open(joinpath(OUT, "summary.txt"), "w") do io
        n = length(rows)
        LABEL === nothing || println(io, "reference: Julia ", reference_version())
        ctl = count(r -> r.c.kind === :control, rows)
        println(io, "cases: $n ($ctl controls, where no inference reaches the output)")
        println(io, "default and --compile=min agree: $(count(r -> r.def == r.mn, rows)) of $n")
        for (name, f) in (("stage 1 as written", r -> r.lit), ("stage 1 fixed", r -> r.fix))
            vs = [verdict(r, f(r)) for r in rows if r.c.kind !== :control]
            println(io, "\n$name, over the $(length(vs)) non-control cases:")
            for v in ("match", "DIFFERS", "refused")
                println(io, "  $v: $(count(==(v), vs))")
            end
            for r in rows
                verdict(r, f(r)) == "DIFFERS" || continue
                println(io, "  DIFFERS $(r.c.id): julia $(r.def), model $(f(r))")
            end
            println(io, "  by group (match/differs/refused):")
            for g in ("A", "B", "C", "D", "E")
                gv = [verdict(r, f(r)) for r in rows if r.c.group == g && r.c.kind !== :control]
                isempty(gv) && continue
                println(io, "    $g: $(count(==("match"), gv))/$(count(==("DIFFERS"), gv))/$(count(==("refused"), gv))")
            end
        end
        diffs = [r for r in rows if r.def != r.mn]
        isempty(diffs) || println(io, "\nmodes differ: ", join([r.c.id for r in diffs], ", "))
    end
    print(read(joinpath(OUT, "summary.txt"), String))
end

main()
