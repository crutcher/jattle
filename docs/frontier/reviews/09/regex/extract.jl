# Every regex literal (r"..."flags) and Regex("literal"[, "flags"]) call in Julia 1.14.0-rc1's base/ and
# in-tree stdlibs, from the parsed source (so docstrings and doctests are excluded).
# Usage: julia +1.14.0-rc1 extract.jl <dir holding base/ and stdlib/> <out.tsv>
# Output: where, kind, flags, pattern as hex UTF-8 (patterns hold tabs and backslashes).
root, out = ARGS
rows = Tuple{String, String, String, String}[]
function walk(ex, file, line)
    ex isa LineNumberNode && return ex.line
    ex isa Expr || return line
    if ex.head === :macrocall && ex.args[1] === Symbol("@r_str")
        l = ex.args[2] isa LineNumberNode ? ex.args[2].line : line
        pat = ex.args[3]
        flags = length(ex.args) >= 4 ? string(ex.args[4]) : ""
        pat isa String && push!(rows, ("$file:$l", "r\"\"", flags, bytes2hex(codeunits(pat))))
        return line
    elseif ex.head === :call && ex.args[1] === :Regex && length(ex.args) >= 2 && ex.args[2] isa String
        flags = length(ex.args) >= 3 && ex.args[3] isa String ? ex.args[3] : ""
        push!(rows, ("$file:$line", "Regex()", flags, bytes2hex(codeunits(ex.args[2]))))
    end
    for a in ex.args
        line = walk(a, file, line)
    end
    return line
end
for top in ("base", "stdlib"), (dir, _, files) in walkdir(joinpath(root, top)), f in files
    endswith(f, ".jl") || continue
    path = joinpath(dir, f)
    rel = relpath(path, root)
    occursin("/test/", rel) && continue   # stdlib tests aren't library code
    walk(Meta.parseall(read(path, String); filename = rel), rel, 0)
end
open(out, "w") do io
    println(io, "where\tkind\tflags\tpattern_hex")
    for r in rows; println(io, join(r, '\t')); end
end
println(length(rows), " patterns: ", count(r -> startswith(r[1], "base/"), rows), " in base/, ",
        count(r -> startswith(r[1], "stdlib/"), rows), " in stdlib/ (tests excluded)")
