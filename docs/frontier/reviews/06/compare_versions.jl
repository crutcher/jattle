# What a Julia version changes (RFC 06, Follow-up work item 2): each version's answers against
# 1.14.0-rc1's, from the files `run.jl LABEL`, `random_cases.jl LABEL` and `builtin_rows.jl` wrote in
# `versions/LABEL/`.
#
#   julia --startup-file=no docs/frontier/reviews/06/compare_versions.jl > docs/frontier/reviews/06/versions/comparison.txt

const HERE = @__DIR__
const BASE = "rc1"
const OTHERS = ["1.12.6", "nightly-20261223", "patched"]
const NAMES = Dict("rc1" => "1.14.0-rc1", "1.12.6" => "1.12.6", "nightly-20261223" => "nightly 1.15.0-DEV.1397",
                   "patched" => "the 1.14 patches build, 1.14.0-rc1.10")

rows(path) = [split(l, '\t') for l in eachline(path)]
function table(label, file)
    rs = rows(joinpath(HERE, "versions", label, file))
    hdr = rs[1]
    Dict(String(r[1]) => Dict(String(h) => String(get(r, i, "")) for (i, h) in enumerate(hdr)) for r in rs[2:end] if length(r) >= 3)
end

function cases(file, what)
    println("## $what\n")
    base = table(BASE, file)
    for L in OTHERS
        t = table(L, file)
        for (mode, col) in (("default", "julia_default"), ("--compile=min", "julia_compile_min"))
            d = sort([id for id in keys(base) if haskey(t, id) && t[id][col] != base[id][col]])
            println("$(NAMES[L]), $mode: $(length(d)) of $(length(base)) differ from 1.14.0-rc1")
            for id in d
                println("  ", id, ": ", t[id][col], "  (rc1: ", base[id][col], ")")
            end
        end
    end
    println()
end

function builtins()
    println("## inference's answer for each builtins-table row (builtin_rows.jl)\n")
    load(L, m) = Dict((r[1], r[2], r[3]) => r[4] for r in rows(joinpath(HERE, "versions", L, "builtins_$m.tsv")))
    for m in ("default", "min")
        base = load(BASE, m)
        nrows = length(unique(k[1] for k in keys(base)))
        println("mode $(m == "min" ? "--compile=min" : "default"): $(length(base)) signatures over $nrows rows")
        for L in OTHERS
            t = load(L, m)
            d = sort([k for k in keys(base) if get(t, k, "?") != base[k]])
            println("  $(NAMES[L]): $(length(d)) signatures differ, in $(length(unique(k[1] for k in d))) rows")
            for k in d
                println("    ", k[1], " ", k[3], " (", k[2], "): ", t[k], "  (rc1: ", base[k], ")")
            end
        end
    end
    for L in [BASE; OTHERS]
        a = load(L, "default"); b = load(L, "min")
        d = sort([k for k in keys(a) if get(b, k, "?") != a[k]])
        println("$(NAMES[L]), default against --compile=min: $(length(d)) signatures differ",
                L == BASE ? " (`builtin_rows.jl` asks at run time in both modes, so these are run-time answers;" *
                " what folding answers shows in the cases)" : "")
        for k in d
            println("    ", k[1], " ", k[3], ": ", a[k], " / ", b[k])
        end
    end
    println()
end

# Which of model_fixed.jl's seven rules each difference touches, by hand from the differences above.
const RULES = """
## which of model_fixed.jl's seven rules each difference touches

- `C-bcast-typeof` under `--compile=min` (1.12.6 `Type{Int64}[]`, 1.14 `Core.TypeEgal{Int64}[]`):
  rule 6, the `Type{T}` element. Folded at compile time the element widens to `DataType` in every
  version, and that is what the default mode prints; run at run time, inference keeps the exact type,
  which 1.14 spells `Core.TypeEgal{T}` (`typeegal.md`). The rule holds; what changes is the
  compile-mode answer's spelling.
- `typeof` (5 signatures): rules 1 and 6. Of a value of concrete type `T` (4 signatures: `Int64`,
  `Float64`, `Tuple{Int64, Bool}`, and each member of `Union{Float64, Int64}`), 1.14 answers
  `Core.TypeEgal{T}`, the exact type of the constant `T`, where 1.12.6 answered `Type{T}`. Of a value
  known only as `Type{Int64}` (any type `==` to `Int64`, after JuliaLang/julia#62263), 1.14 answers
  `DataType`, 1.12.6 `Type{DataType}`.
- `tuple` at `Type{Int64}` (1 signature): rule 6. 1.14 widens such an element to `Type`, 1.12.6 to
  `DataType`. At `Core.TypeEgal{Int64}`, the argument a constant type has, 1.14 still answers
  `Tuple{DataType}` (checked by hand: `Base._return_type(tuple, Tuple{Core.TypeEgal{Int64}})`), so
  the cases, whose types are constants, don't see it.
- Rules 2, 3, 4, 5 and 7: no difference in any version or mode.
"""

println("# RFC 06, follow-up item 2: what a Julia version changes\n")
println("Each version's answers against 1.14.0-rc1's, the reference. The driver and the models ran on rc1.\n")
cases("results.tsv", "the review's 152 cases (run.jl)")
cases("random_results.tsv", "the review's 200 random cases, seed 20261223 (random_cases.jl)")
builtins()
print(RULES)
