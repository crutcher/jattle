# The oracle for the regex difftest: Julia 1.14.0-rc1's own Regex on each case.
# Input lines: id, flags, pattern as hex UTF-8, subject as hex UTF-8 (tab-separated).
# Output lines: id, then "nomatch", "match <byte offset> <match hex> <capture hex or ->...", or
# "error <message>".
# Usage: julia +1.14.0-rc1 oracle.jl <cases.tsv> <out.tsv>
cases, out = ARGS
cache = Dict{Tuple{String, String}, Any}()
open(out, "w") do io
    for line in eachline(cases)
        id, flags, ph, sh = split(line, '\t'; limit = 4)
        pat = String(hex2bytes(ph)); subj = String(hex2bytes(sh))
        r = get!(cache, (pat, flags)) do
            try Regex(pat, flags) catch e; e end
        end
        res = if r isa Exception
            "error " * replace(sprint(showerror, r), '\n' => ' ')
        else
            try
                m = match(r, subj)
                m === nothing ? "nomatch" :
                    join(["match", string(m.offset - 1), bytes2hex(codeunits(m.match)),
                          (c === nothing ? "-" : bytes2hex(codeunits(c)) for c in m.captures)...], ' ')
            catch e
                "error " * replace(sprint(showerror, e), '\n' => ' ')
            end
        end
        println(io, id, '\t', res)
    end
end
