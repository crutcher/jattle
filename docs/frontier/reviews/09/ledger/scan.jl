# Rescan of #103's foreign-symbol count, on Julia 1.14.0-rc1's base/ (static sites only: parsed source,
# no lowering, so `@eval` loops count once and symbols built by interpolation are missed).
# Usage: julia +1.14.0-rc1 scan.jl <dir holding base/> <out.tsv>
root, out = ARGS
sites = Dict{String, Vector{String}}()   # symbol => files, one entry per site
lib = Dict{String, String}()
kinds = Dict{String, Int}()
unresolved = String[]

name_of(x) = x isa QuoteNode ? string(x.value) : x isa String ? x : x isa Symbol ? nothing : nothing
function record(sym, libexpr, file, kind)
    kinds[kind] = get(kinds, kind, 0) + 1
    if sym === nothing
        push!(unresolved, "$file: $kind")
        return
    end
    push!(get!(sites, sym, String[]), file)
    libexpr === nothing || (lib[sym] = string(libexpr))
end
function target(fn)   # ccall's first argument: :f, "f", (:f, lib), or a variable
    if fn isa Expr && fn.head === :tuple
        return name_of(fn.args[1]), fn.args[2]
    end
    return name_of(fn), nothing
end
function ccall_macro_target(ex)   # @ccall [lib.]f(args...)::T
    ex isa Expr && ex.head === :(::) && (ex = ex.args[1])
    ex isa Expr && ex.head === :call || return nothing, nothing
    f = ex.args[1]
    if f isa Expr && f.head === :.
        return name_of(f.args[2]), f.args[1]
    elseif f isa Expr && f.head === :$
        return nothing, nothing
    end
    return string(f), nothing
end
function walk(ex, file)
    ex isa Expr || return
    if ex.head === :call && ex.args[1] === :ccall && length(ex.args) >= 2
        fn = ex.args[2]
        conv = length(ex.args) >= 3 ? ex.args[3] : nothing
        s, l = target(fn)
        record(s, l, file, conv === :llvmcall ? "llvmcall" : "ccall")
    elseif ex.head === :call && ex.args[1] === :cglobal && length(ex.args) >= 2
        s, l = target(ex.args[2]); record(s, l, file, "cglobal")
    elseif ex.head === :macrocall && ex.args[1] in (Symbol("@ccall"), GlobalRef(Base, Symbol("@ccall")))
        body = ex.args[end]
        body isa Expr && body.head === :macrocall && (body = body.args[end])   # @ccall gc_safe=true ...
        s, l = ccall_macro_target(body); record(s, l, file, "@ccall")
    end
    for a in ex.args
        walk(a, file)
    end
end
for (dir, _, files) in walkdir(joinpath(root, "base")), f in files
    endswith(f, ".jl") || continue
    path = joinpath(dir, f)
    rel = relpath(path, root)
    walk(Meta.parseall(read(path, String); filename = rel), rel)
end

function family(s, l)
    l = something(l, "")
    startswith(s, "jl_") && return "jl_*"
    startswith(s, "ijl_") && return "jl_*"
    startswith(s, "ios_") && return "ios_*"
    startswith(s, "uv_") && return "libuv"
    startswith(s, "utf8proc_") && return "utf8proc"
    startswith(s, "pcre2_") && return "PCRE2"
    startswith(s, "mpfr_") && return "MPFR"
    (startswith(s, "__gmp") || occursin("gmp", l)) && return "GMP"
    startswith(s, "llvm.") && return "LLVM"
    # Windows and macOS APIs: CamelCase, or a leading underscore and a w (wide-character CRT)
    (occursin(r"^[A-Z][a-z]+[A-Z]", s) || occursin(r"^_w", s) || l in ("libkernel32", "kernel32", "advapi32", ":kernel32", ":advapi32", ":userenv", ":ntdll", "\"kernel32\"", "\"advapi32\"")) && return "Windows/macOS"
    return "libc and other"
end
fam = Dict(s => family(s, get(lib, s, nothing)) for s in keys(sites))
open(out, "w") do io
    println(io, "symbol\tfamily\tsites\tfiles\tlibrary")
    for s in sort!(collect(keys(sites)); by = s -> (fam[s], s))
        fs = unique(sites[s])
        println(io, s, '\t', fam[s], '\t', length(sites[s]), '\t', join(first(fs, 3), ","), length(fs) > 3 ? ",…" : "", '\t', get(lib, s, ""))
    end
end
println("sites by kind: ", sort!(collect(kinds)))
println("distinct symbols: ", length(sites), "; unresolved sites (symbol computed): ", length(unresolved))
counts = Dict{String, Int}()
for s in keys(sites); counts[fam[s]] = get(counts, fam[s], 0) + 1; end
for (k, v) in sort!(collect(counts); by = last, rev = true); println("  ", rpad(k, 16), v); end
println("jl_* used at one site: ", count(s -> fam[s] == "jl_*" && length(sites[s]) == 1, keys(sites)),
        " of ", counts["jl_*"])
