# Extra observations in rc1 only. The seven trials run without these hooks.
using Serialization
include(joinpath(@__DIR__, "programs", "trace.jl"))
include(joinpath(@__DIR__, "programs", "garbage.jl"))

function report_exception()
    try
        one()
    catch e
        trace = stacktrace(catch_backtrace())
        println("threw ", e, " in ", join((f.func for f in trace[1:5]), " "))
    end
end
report_exception()

# A yielded task is still started, with work left to do.
function try_save()
    parent = current_task()
    job = Task(() -> yieldto(parent, 19))
    yieldto(job)
    try
        serialize(IOBuffer(), job)
        println("serialized")
    catch e
        println(sprint(showerror, e))
    end
end
try_save()

# Instrument a separate copy of the allocation pattern. Do not depend
# on the compiler's choice of the last live register of the creator.
function parcels()
    saved = Parcel(41)
    weak = [WeakRef(saved)]
    p = Parcel(0)
    push!(weak, WeakRef(p))
    for n in 8:-1:1
        p = Parcel(n)
        push!(weak, WeakRef(p))
    end
    return saved, p, weak
end

function count_live()
    saved, p, weak = parcels()
    GC.@preserve saved p begin
        GC.gc(true)
        println("retained ", count(r -> r.value !== nothing, weak), "/", length(weak))
    end
end
count_live()

# Check the primitive used by Orders. Each IOStream byte write calls ios_putc.
mktemp() do _, io
    a = write(io, UInt8(65))
    b = write(io, UInt8(66))
    seekstart(io)
    println("ios_putc ", read(io, String), " returned ", a, " ", b)
end
