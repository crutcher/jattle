# Claim 3: hashing and identity. Run in several processes and compare.
println(Dict(:zeta => 1, :alpha => 2, :beta => 3, :gamma => 4))
println(Set([:a, :b, :c, :d]))
println(Dict("zeta" => 1, "alpha" => 2, "beta" => 3, "gamma" => 4))
println(Dict(Int => 1, String => 2, Bool => 3, Float64 => 4))
println("objectid(Int)=", objectid(Int), " objectid(Vector{Int})=", objectid(Vector{Int}), " hash(Int)=", hash(Int))
println("objectid(:a)=", objectid(:a), " objectid(\"a\")=", objectid("a"), " hash(\"a\")=", hash("a"))
println("objectid(Main)=", objectid(Main), " objectid(Base)=", objectid(Base))
struct S end
module M; struct S end; struct T end; end
println("objectid(Main.S)=", objectid(S), " objectid(M.S)=", objectid(M.S), " objectid(M.T)=", objectid(M.T))
println(Dict(S => 1, M.S => 2, M.T => 3, Int => 4))
println(Dict(1.5 => 1, 2.5 => 2, 3.5 => 3, 0.25 => 4), " ", Dict((1, 2) => 1, (3, 4) => 2, (5, 6) => 3))
# Type-name hashes mix in the module's build id (src/datatype.c:85), which is set from the clock and
# jl_rand when the module is made (src/module.c:602). Core, Base and Main were made when the system
# image was built, so theirs are constants of that image; a module made at run time gets a new one.
for m in (Core, Base, Main, M)
    println("build_id.lo(", m, ") = ", repr(UInt64(Base.module_build_id(m) % UInt64)))
end
