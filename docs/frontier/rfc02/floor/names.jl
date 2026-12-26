# Resolve printed GlobalRefs against this release, including Core.getproperty = getfield.
for m in (Core, Base, Core.Intrinsics, Base.Rounding, Base.GC, Base.CoreDocs, Core.IR, Core.OptimizedGenerics)
    for n in sort!(unique!(names(m, all=true, imported=true, usings=true)))
        isdefined(m, n) || continue
        x = getglobal(m, n)
        if x isa Core.IntrinsicFunction
            println(m, ".", n, '\t', nameof(x), '\t', reinterpret(UInt32, x))
        elseif x isa Core.Builtin
            raw = String(nameof(typeof(x)))[2:end]
            key = raw == "===" ? "egal" : raw == "<:" ? "subtype" : chopsuffix(raw, "!")
            println(m, ".", n, '\t', key, "\t-")
        end
    end
end
