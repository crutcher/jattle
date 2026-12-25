# Follow-up item 1: RFC 06's probe corpus under each compile mode.
#
# RFC 06's review (`docs/frontier/reviews/06/run.jl` on `review/rfc-06`) ran its 152 cases under the
# default mode and `--compile=min` only. Its `run.jl` writes every program to `corpus.txt` (and
# `random_cases.jl` its 200 held-out ones to `random_corpus.txt`), one `## id` line before each. This
# script reads those files, runs each program in a fresh reference process under every mode below, and
# counts the cases whose output differs from the default's.
#
#   julia +1.14.0-rc1 --startup-file=no modes06.jl CORPUS.txt [MORE.txt ...]
#
# The reference binary is `$JULIA` (default `julia`), called with `+1.14.0-rc1`.

const JULIA = get(ENV, "JULIA", "julia")
const MODES = [("default", String[]), ("O1", ["-O1"]), ("O0", ["-O0"]), ("min", ["--compile=min"])]

function read_corpus(path)
    cases = Tuple{String,String}[]
    id = nothing; buf = IOBuffer()
    for line in eachline(path)
        if startswith(line, "## ")
            id === nothing || push!(cases, (id, String(take!(buf))))
            id = first(split(line[4:end]))
        else
            println(buf, line)
        end
    end
    id === nothing || push!(cases, (id, String(take!(buf))))
    cases
end

function reference(src, dir, id, flags)
    path = joinpath(dir, id * ".jl")
    isfile(path) || write(path, src)
    cmd = `nice -n 19 taskset -c 16-31 $JULIA +1.14.0-rc1 --startup-file=no --history-file=no $flags $path`
    out = IOBuffer(); err = IOBuffer()
    success(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    s = rstrip(String(take!(out))); e = String(take!(err))
    isempty(e) ? s : s * "  [stderr: " * first(split(e, '\n')) * "]"
end

function main(paths)
    VERSION == v"1.14.0-rc1" || @warn "the driver isn't running on 1.14.0-rc1" VERSION
    for path in paths
        cases = read_corpus(path)
        dir = mktempdir()
        rows = asyncmap(cases; ntasks = 4) do (id, src)
            (id, [reference(src, dir, id, flags) for (_, flags) in MODES])
        end
        println("== ", basename(path), ": ", length(rows), " cases")
        for (k, (name, _)) in enumerate(MODES)
            k == 1 && continue
            d = [(id, o) for (id, o) in rows if o[k] != o[1]]
            println("  $name same as default: $(length(rows) - length(d)) of $(length(rows))")
            for (id, o) in d
                println("    $id: default $(o[1]) | $name $(o[k])")
            end
        end
    end
end

main(ARGS)
