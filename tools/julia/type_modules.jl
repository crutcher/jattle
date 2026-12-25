# The modules of the system image that declare a type, in the build-id table's order (#1610): shared by
# tools/julia/build_ids.jl, which writes the table, and tools/julia/builtin_types.jl, which names each
# builtin declaration's type name's module by its index there. Included, never run alone.

# The modules reachable from the roots that own a type binding of their own.
function type_modules()
    seen = Set{Module}()
    owners = Set{Module}()
    function walk(m::Module)
        m in seen && return
        push!(seen, m)
        for n in Base.names(m; all = true, imported = false)
            isdefined(m, n) || continue
            v = try
                getglobal(m, n)
            catch
                continue
            end
            if v isa Module && parentmodule(v) === m && v !== m
                walk(v)
            elseif v isa Type
                u = Base.unwrap_unionall(v)
                u isa DataType && parentmodule(u) === m && push!(owners, m)
            end
        end
    end
    foreach(walk, (Core, Base, Main))
    for m in values(Base.loaded_modules)
        walk(m)
    end
    sort!(collect(owners); by = m -> join(fullname(m), "."))
end

modname(m) = join(fullname(m), ".")
