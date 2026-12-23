r = Regex("(a+)+\$"); try; println(occursin(r, "a"^40*"b")) catch e; println(typeof(e), " ", sprint(showerror,e)) end
try; Regex("(") catch e; println(sprint(showerror,e)) end
println(match(r"(?<y>\d+)-(\d+)", "2026-12"))
println(replace("abc", r"(.)" => s"\1\1"))
println(Dict(:zeta=>1,:alpha=>2,:beta=>3,:gamma=>4)); println(Set([:a,:b,:c,:d])); println(Dict(Int=>1, String=>2, Bool=>3))
println(occursin(r"\w+", "é"), " ", match(r"\d", "٣"))
println(parse(Float64,"1e400"), " ", tryparse(Float64,"0x1p3"), " ", tryparse(Float64,"infinity"))
