# Are type hashes a function of Julia's source, or of the system image? Run under several builds.
# typename hash = bitmix(bitmix(module.build_id.lo or 0, name hash), 0xa1ada1da) (src/datatype.c:85).
println(Base.GIT_VERSION_INFO.commit_short, " (", Base.GIT_VERSION_INFO.branch, ")")
println("build_id.lo Core ", repr(UInt64(Base.module_build_id(Core) % UInt64)),
        " Base ", repr(UInt64(Base.module_build_id(Base) % UInt64)),
        " Main ", repr(UInt64(Base.module_build_id(Main) % UInt64)))
for T in (Any, Int64, Bool, Float64, String, Symbol, Char, UInt8, Nothing, Vector{Int}, Tuple{Int,Int},
          Dict{Int,Int}, Base.RefValue{Int}, IOBuffer)
    println(rpad(string(T), 22), " hash ", hash(T))
end
struct S end
println(rpad("Main.S", 22), " hash ", hash(S))
println(Dict(Int => 1, String => 2, Bool => 3, Float64 => 4))
println(Dict(:zeta => 1, :alpha => 2, :beta => 3, :gamma => 4), " ", Dict("zeta" => 1, "alpha" => 2, "beta" => 3), " ", Dict(1.5 => 1, 2.5 => 2, 0.25 => 3), " ", Dict('a' => 1, 'z' => 2, 'm' => 3))
