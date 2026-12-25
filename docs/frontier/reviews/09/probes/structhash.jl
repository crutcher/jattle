# Default hash of an immutable struct instance is objectid-based, and objectid mixes in the type's
# hash (src/builtins.c:575, immut_id_(dt, v, dt->hash)), which mixes in its module's build id.
struct P; x::Int; end
module M; struct Q; x::Int; end; end
println(Base.GIT_VERSION_INFO.commit_short, " hash(P(1))=", hash(P(1)), " hash(M.Q(1))=", hash(M.Q(1)))
println(Dict(P(i) => i for i in 1:6))
println(Dict(M.Q(i) => i for i in 1:6))
println(Set([P(i) for i in 1:6]))
println(unique([P(3), P(1), P(3)]))
