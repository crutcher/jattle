# Claim 4: PCRE2's match limit is observable.
r = Regex("(a+)+\$")
try; println(occursin(r, "a"^40 * "b")); catch e; println(typeof(e), ": ", sprint(showerror, e)); end
try; println(occursin(r, "a"^20 * "b")); catch e; println(typeof(e), ": ", sprint(showerror, e)); end
try; Regex("("); catch e; println(typeof(e), ": ", sprint(showerror, e)); end
# PCRE2's version and its built-in limits (pcre2_config: VERSION = 11, MATCHLIMIT = 4, DEPTHLIMIT = 7, HEAPLIMIT = 12).
buf = Vector{UInt8}(undef, 64)
n = ccall((:pcre2_config_8, Base.PCRE.PCRE_LIB), Cint, (UInt32, Ptr{UInt8}), 11, buf)
println("PCRE2 ", String(buf[1:n-1]))
for (name, what) in (("match limit", 4), ("depth limit", 7), ("heap limit KiB", 12))
    lim = Ref{UInt32}(0)
    ccall((:pcre2_config_8, Base.PCRE.PCRE_LIB), Cint, (UInt32, Ptr{UInt32}), what, lim)
    println(name, " ", lim[])
end
