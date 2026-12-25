for T in (Memory{Int}, Memory{Any}, Memory{Union{Int,Nothing}}, Memory{Nothing}, Memory{Tuple{Int8,Int32}}, MemoryRef{Int}, Vector{Int}, Matrix{Any}, AtomicMemory{Int})
    println(T, " ", [(fieldname(T, i), fieldoffset(T, i), fieldtype(T, i), Base.datatype_pointerfree(T)) for i in 1:fieldcount(T)], " ", Base.datatype_alignment(T), " ", Base.datatype_haspadding(T), " ", Base.datatype_nfields(T), " ", Base.datatype_layoutsize(T), " ", isbitstype(T), " ", Base.allocatedinline(T), " ", ismutabletype(T), " ", try sizeof(T) catch e; typeof(e) end, " ", Base.elsize(T))
end
