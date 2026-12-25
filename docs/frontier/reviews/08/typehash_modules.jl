# Follow-up item 2: how many modules of the reference image declare a type, each with its own
# build_id.lo (src/datatype.c:85). Walks Core, Base, Main and the packages loaded at startup.
#   julia +1.14.0-rc1 --startup-file=no typehash_modules.jl
seen = Set{Module}(); owners = Set{Module}()
function walk(m::Module)
    m in seen && return; push!(seen, m)
    for n in names(m; all=true, imported=false)
        isdefined(m, n) || continue
        v = try getglobal(m, n) catch; continue end
        if v isa Module && parentmodule(v) === m && v !== m
            walk(v)
        elseif v isa Type
            u = Base.unwrap_unionall(v)
            u isa DataType && parentmodule(u) === m && push!(owners, m)
        end
    end
end
foreach(walk, (Core, Base, Main))
for m in values(Base.loaded_modules); walk(m); end
ids = Set(UInt64(Base.module_build_id(m) % UInt64) for m in owners)
println("modules reached: ", length(seen), "; declaring a type: ", length(owners), "; distinct build_id.lo: ", length(ids))
println("top-level packages loaded at startup: ", sort([string(k.name) for k in keys(Base.loaded_modules)]))
