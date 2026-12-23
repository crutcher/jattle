# The shares RFC 06's follow-up item 1 asks for, from `count_corpus.jl`'s records.
#
#   julia --startup-file=no docs/frontier/reviews/06/count_summary.jl > docs/frontier/reviews/06/count/summary.txt
#
# A record is `program ID`, or `result ID SITE CONSULTED EMPTY ELTYPE ENTRY` (a result a hooked site
# made), or `consult ID FRAME true - CALLEE ENTRY` (a consultation outside the hooked sites).
#
# - **Stage 0 refuses** a result from a promote_op site (`accumulate`, `promote_op@…`), and a result
#   that is empty and whose element type came from `_return_type`.
# - **The `Vector{Any}`-first plan** (M8 before M9, #27) also refuses every other result whose element
#   type isn't `Any`: it can build only `Vector{Any}`.
# - **`Vector{T}` for M4's types** (`Int64`, `Float64`, `Bool`, brought forward from M9) refuses, beyond
#   stage 0, the other results whose element type isn't one of those or `Any`.
# - A program is refused if any of its results is.
#
# A row that ends `n=K` stands for K identical rows (`count_corpus.jl`'s `compact`).

const HERE = @__DIR__
const COUNT = joinpath(HERE, "count")

rows(path) = isfile(path) ? [split(l, '\t') for l in eachline(path)] : Vector{SubString{String}}[]

w(r) = startswith(r[end], "n=") ? parse(Int, r[end][3:end]) : 1
nsum(f, rs) = sum((w(r) for r in rs if f(r)); init = 0)

ispromote(site) = site == "accumulate" || startswith(site, "promote_op")
# Consultations whose answer isn't printed (RFC 06 Evidence): `join`'s size hint, `allunique`'s set,
# the state of `Iterators.product`.
unprinted(site) = any(s -> occursin(s, site), ("io.jl:359", "set.jl:526", "iterators.jl:1223", "iterators.jl:1590", "iterators.jl:1602"))

stage0(r) = r[1] == "consult" ? !unprinted(r[3]) :
            ispromote(r[3]) || (r[4] == "true" && r[5] == "true")
anyish(t) = t == "Any" || t == "Pair{Any, Any}"
vany(r) = stage0(r) || (r[1] == "result" && !ispromote(r[3]) && !anyish(r[6]))
# A third plan: concrete `Vector{T}` brought forward for M4's own element types only.
m4(t) = anyish(t) || t in ("Int64", "Float64", "Bool")
vm4(r) = stage0(r) || (r[1] == "result" && !ispromote(r[3]) && !m4(r[6]))

# The Base function the program called: `collect` (a comprehension or `collect`), `map`, ..., or a
# function that made the result for its own use (`allunique`, `println`, `join`, ...).
entryname(e) = first(split(e, ' '))
const DIRECT = Set(["collect", "_collect", "map", "materialize", "Set", "Dict", "unique", "findall", "cumsum",
                    "cumprod", "accumulate", "promote_op", "findmax", "findmin", "eachslice", "*", "broadcast"])
isdirect(r) = entryname(r[7]) in DIRECT

# A site in a stdlib that rc1's default image loads without `using` (count/stdlib_sites.txt lists their
# `promote_op` calls; only LinearAlgebra has any). The counter names a site by its file, not its path.
const STDLIB_FILES = Set(m.captures[1] for m in eachmatch(r"LinearAlgebra/src/([A-Za-z_]+\.jl)",
                                                         read(joinpath(COUNT, "stdlib_sites.txt"), String)))
fromstdlib(r) = r[1] == "result" && (m = match(r" ([A-Za-z_]+\.jl):\d+$", r[3]); m !== nothing && m.captures[1] in STDLIB_FILES)

pct(a, b) = b == 0 ? "-" : string(round(100 * a / b; digits = 1), "%")

function report(io, name, rs; byprogram = true)
    progs = unique(String(r[2]) for r in rs if r[1] == "program" && !endswith(r[2], "(setup)"))
    res = [r for r in rs if r[1] == "result" || r[1] == "consult"]
    printed = [r for r in res if !(r[1] == "consult" && unprinted(r[3]))]
    errs = nsum(r -> r[1] == "error", rs)
    println(io, "## ", name)
    println(io)
    println(io, "programs: $(length(progs))", errs > 0 ? " (statements that threw, as some doctests mean to: $errs)" : "")
    reach = Set(String(r[2]) for r in printed)
    p0 = Set(String(r[2]) for r in printed if stage0(r))
    pa = Set(String(r[2]) for r in printed if vany(r))
    pm = Set(String(r[2]) for r in printed if vm4(r))
    println(io, "  reach a site whose answer is printed: $(length(reach)) ($(pct(length(reach), length(progs))))")
    println(io, "  refused by stage 0: $(length(p0)) ($(pct(length(p0), length(progs))))")
    println(io, "  refused by the Vector{Any}-first plan: $(length(pa)) ($(pct(length(pa), length(progs))))")
    println(io, "  refused with Vector{T} for M4's types: $(length(pm)) ($(pct(length(pm), length(progs))))")
    n = nsum(_ -> true, printed)
    n0 = nsum(stage0, printed); na = nsum(vany, printed)
    nempty = nsum(r -> r[1] == "result" && !ispromote(r[3]) && r[4] == "true" && r[5] == "true", printed)
    npro = nsum(r -> r[1] == "result" && ispromote(r[3]), printed)
    println(io, "results at a site whose answer is printed: $n")
    println(io, "  refused by stage 0: $n0 ($(pct(n0, n))): empty with an inferred element type $nempty, promote_op sites $npro")
    println(io, "  refused by the Vector{Any}-first plan: $na ($(pct(na, n)))")
    nm = nsum(vm4, printed)
    println(io, "  refused with Vector{T} for M4's types: $nm ($(pct(nm, n)))")
    ns = nsum(r -> stage0(r) && fromstdlib(r), printed)
    if ns > 0
        ps = Set(String(r[2]) for r in printed if stage0(r) && fromstdlib(r))
        pb = Set(String(r[2]) for r in printed if stage0(r) && !fromstdlib(r))
        println(io, "  stage 0's refusals by where the site is: base $(n0 - ns) results in $(length(pb)) programs;",
                " stdlib in the image (LinearAlgebra) $ns results in $(length(ps)) programs,",
                " $(length(setdiff(ps, pb))) of them refused for nothing else")
    end
    d = [r for r in printed if isdirect(r)]
    nd = nsum(_ -> true, d)
    println(io, "  of them, made by the collection the program called (not inside another Base function): $nd;",
            " stage 0 refuses $(nsum(stage0, d)) ($(pct(nsum(stage0, d), nd))),",
            " Vector{Any}-first $(nsum(vany, d)) ($(pct(nsum(vany, d), nd)))")
    un = [r for r in res if r[1] == "consult" && unprinted(r[3])]
    if !isempty(un)
        println(io, "consultations whose answer isn't printed: $(nsum(_ -> true, un))")
        us = Dict{String,Int}()
        for r in un
            us[r[3]] = get(us, r[3], 0) + w(r)
        end
        for (k, v) in sort(collect(us); by = x -> -x[2])
            println(io, "  ", rpad(k, 44), v)
        end
    end
    println(io, "\nby site (results / refused by stage 0):")
    sites = Dict{String,Vector{Int}}()
    for r in printed
        k = r[1] == "consult" ? "consult " * r[3] : replace(r[3], r" [^ ]*:\d+$" => "")
        v = get!(sites, k, [0, 0]); v[1] += w(r); v[2] += stage0(r) * w(r)
    end
    for (k, v) in sort(collect(sites); by = x -> -x[2][1])
        println(io, "  ", rpad(k, 44), v[1], " / ", v[2])
    end
    println(io, "\nby the Base function the program called (results / refused by stage 0):")
    ents = Dict{String,Vector{Int}}()
    for r in printed
        v = get!(ents, entryname(r[7]), [0, 0]); v[1] += w(r); v[2] += stage0(r) * w(r)
    end
    for (k, v) in sort(collect(ents); by = x -> -x[2][1])
        println(io, "  ", rpad(k, 44), v[1], " / ", v[2])
    end
    if byprogram
        println(io, "\nrefused results, each with its program (site, empty, element type, entry):")
        for r in printed
            stage0(r) || continue
            println(io, "  ", r[2], ": ", r[3], "  empty=", r[5], "  ", r[6], "  ", r[7], w(r) > 1 ? "  (×$(w(r)))" : "")
        end
    end
    println(io)
end

function main()
    io = stdout
    println(io, "# RFC 06, follow-up item 1: how often programs reach inference (Julia 1.14.0-rc1)\n")
    cases = rows(joinpath(COUNT, "cases.tsv"))
    tests = rows(joinpath(COUNT, "tests.tsv"))
    manual = rows(joinpath(COUNT, "manual.tsv"))
    isempty(manual) || report(io, "corpus M: the manual's doctests (count/manual_corpus.txt)", manual)
    if !isempty(tests)
        report(io, "corpus T: rc1's test files, one program per top-level testset", tests; byprogram = false)
        println(io, "### corpus T, per file\n")
        files = unique(first(split(r[2], " |")) for r in tests)
        for f in files
            rs = [r for r in tests if first(split(r[2], " |")) == f]
            progs = unique(r[2] for r in rs if r[1] == "program")
            pr = [r for r in rs if (r[1] == "result" || r[1] == "consult") && !(r[1] == "consult" && unprinted(r[3]))]
            p0 = unique(r[2] for r in pr if stage0(r))
            println(io, "  ", rpad(f, 18), "programs $(length(progs)), refused by stage 0 $(length(p0)); ",
                    "results $(nsum(_ -> true, pr)), stage 0 refuses $(nsum(stage0, pr)), Vector{Any}-first $(nsum(vany, pr))")
        end
        println(io)
    end
    isempty(cases) || report(io, "the review's 152 cases (designed around the rules, not sampled)", cases; byprogram = false)
end

main()
