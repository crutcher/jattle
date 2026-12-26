# Run in a fresh process. Use only checked references and live, aligned pointers.
macro probe(key, call)
    label = string(key, "\t", call, "\t")
    quote
        answer = try
            repr($(esc(call)))
        catch err
            sprint(showerror, err)
        end
        println($label, replace(answer, "\n" => "\\n"))
    end
end

@probe memorynew length(Core.memorynew(Memory{Int}, 2))
@probe memorynew Core.memorynew(Memory{Int}, 0) === Core.memorynew(Memory{Int}, 0)
@probe memorynew Core.memorynew(Memory{Any}, false)
@probe memorynew Core.memorynew(Memory{Any}, -1)

m = fill!(Core.memorynew(Memory{Int}, 2), 0)
r = Core.memoryrefnew(m)
empty_ref = Core.memoryrefnew(Core.memorynew(Memory{Int}, 0))
@probe memoryrefnew Core.memoryrefoffset(Core.memoryrefnew(m, 2, true))
@probe memoryrefnew Core.memoryrefoffset(Core.memoryrefnew(Core.memoryrefnew(m, 2), 0, true))
@probe memoryrefnew Core.memoryrefoffset(Core.memoryrefnew(Core.memorynew(Memory{Int}, 0)))
@probe memoryrefnew Core.memoryrefnew(m, 3, true)
@probe memoryrefset Core.memoryrefset!(r, 91, :not_atomic, true)
@probe memoryrefset Core.memoryrefset!(r, false, :not_atomic, true)
@probe memoryrefset Core.memoryrefset!(r, 1, :monotonic, true)
@probe memoryrefset Core.memoryrefset!(empty_ref, 1, :not_atomic, true)
@probe memoryrefget Core.memoryrefget(r, :not_atomic, true)
@probe memoryrefget Core.memoryrefget(Core.memoryrefnew(Memory{Any}(undef, 1)), :not_atomic, true)
@probe memoryrefget Core.memoryrefget(empty_ref, :not_atomic, true)
@probe memoryrefget Core.memoryrefget(r, :monotonic, true)

mutable struct Box
    n::Int
    const tag::Symbol
end
b = Box(0, :ok)
@probe getfield getfield(b, :tag)
@probe getfield getfield(Core, :Int, :not_atomic)
@probe getfield getfield((1, 2), 0)
@probe getfield getfield(b, :absent)
@probe getfield getfield(b, 1, :monotonic)
@probe setfield setfield!(b, :n, 12)
@probe setfield setfield!(b, 1, false)
@probe setfield setfield!(b, :tag, :ok)
@probe setfield setfield!((1, 2), 1, 2)
@probe fieldtype fieldtype(Box, :tag)
@probe fieldtype fieldtype(Union{Tuple{Int},Tuple{Bool,Symbol}}, 2)
@probe fieldtype fieldtype(Tuple{Int}, 2)
@probe fieldtype fieldtype(Box, :absent)
@probe fieldtype fieldtype(Tuple{Int}, 2^32 + 1)
@probe nfields nfields(b)
@probe nfields nfields(Box)
@probe nfields nfields(Core.svec(1, 2))
@probe sizeof sizeof("π")
@probe sizeof sizeof(Core.svec(1, 2))
@probe sizeof sizeof(Memory{Union{UInt8,Nothing}}(undef, 2))
@probe sizeof sizeof(Real)
@probe sizeof sizeof(Union{})

bytes = UInt8[0x41, 0x42]
refs = Any[:ok]
GC.@preserve bytes refs begin
    @probe pointerref Core.Intrinsics.pointerref(pointer(bytes), 1, 1)
    @probe pointerref Core.Intrinsics.pointerref(pointer(bytes), 2, 1)
    @probe pointerref Core.Intrinsics.pointerref(pointer(refs), 1, 1)
    @probe pointerref Core.Intrinsics.pointerref(pointer(bytes), UInt(1), 1)
end
