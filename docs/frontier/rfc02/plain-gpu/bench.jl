# Two single-threaded rc1 processes share three vectors via a temporary file.
using Mmap
module Reference
include(joinpath(@__DIR__, "../unknown-inputs/programs.jl"))
end
const lib = ARGS[1]
const path = ARGS[2]
const capacity = parse(Int, ARGS[3])

function arrays()
    open(path, "r+") do io
        ntuple(j -> Mmap.mmap(io, Vector{Int64}, capacity, 8 * capacity * (j - 1)), 3)
    end
end

function cpu!(op, a, b, out, lo, hi)
    if op == 0
        @inbounds for k in lo:hi
            out[k] = Reference.gcds(a[k], b[k])
        end
    elseif op == 1
        @inbounds for k in lo:hi
            out[k] = Reference.power(a[k], b[k])
        end
    else
        @inbounds for k in lo:hi
            out[k] = Reference.pairs(a[k])
        end
    end
end

function worker()
    a, b, ref = arrays()
    println("ready")
    flush(stdout)
    for line in eachline(stdin)
        line == "stop" && break
        op, n = parse.(Int, split(line))
        @assert 0 <= n <= capacity
        cpu!(op, a, b, ref, n ÷ 2 + 1, n)
        println("done")
        flush(stdout)
    end
end

function two!(io, op, a, b, ref, n)
    println(io, op, " ", n)
    flush(io)
    cpu!(op, a, b, ref, 1, n ÷ 2)
    @assert readline(io) == "done"
end

# For these finite test sets only. Reject a marker collision even if both words agree.
const marker = reinterpret(Int64, 0xaaaaaaaaaaaaaaaa)  # driver.cu fills each byte with 0xaa
reset!(v, n) = fill!(view(v, 1:n), marker)

function gpu!(op, n, a, b, out)
    reset!(out, n)
    ms = zeros(2)
    @assert ccall((:measure, lib), Cint, (Cint, Csize_t, Ptr{Int64}, Ptr{Int64}, Ptr{Int64}, Ptr{Float64}),
                  op, n, a, b, out, ms) == 0
    return ms
end

function check!(what, n, a, b, ref, out)
    @inbounds for k in 1:n
        ref[k] == marker && error("$what at $k has an unwritten reference word or a marker collision")
        ref[k] == out[k] || error("$what at $k ($(a[k]), $(b[k])) Julia=$(ref[k]) GPU=$(out[k])")
    end
end

function edges!(a, b, ref, out)
    top = typemax(Int64)
    low = typemin(Int64)
    cases = ([(top, top), (top-1, (top-1)÷2), (1, 1), (13, 8), (2, 101), (77, 1)],
             [(x,y) for x in (low, -3, -1, 0, 1, 2, top) for y in (low, -1, 0, 1, 2, 3, 63, 64, top)],
             [(x,0) for x in (low, -1, 0, 1, 2, 3, 4, 17, 101, 512)])
    for op in 0:2
        data = cases[op+1]
        for k in 1:513
            a[k], b[k] = data[mod1(k, length(data))]
        end
        for n in (0, 1, 31, 32, 33, 255, 256, 257, 513)
            reset!(ref, n)
            cpu!(op, a, b, ref, 1, n)
            gpu!(op, n, a, b, out)
            check!("edge $op", n, a, b, ref, out)
        end
    end
    println("PASS all three maps, edge words and 9 lengths")
end

function inputs!(kind, a, b, n)
    half = n ÷ 2
    @inbounds for k in 0:n-1
        if kind == :grid
            side = isqrt(n)
            x, y = 1 + k ÷ side, 1 + k % side
        elseif kind in (:uniform, :long128, :long32, :outliers)
            # One long call per span, the others return immediately. Mean 32.
            span = kind == :uniform ? 1 : kind == :long128 ? n ÷ 128 : kind == :long32 ? n ÷ 32 : half
            scale = k + 1
            visits = k % span == 0 ? 31 * span + 1 : 1
            x, y = visits * scale, scale
        elseif kind in (:equal, :grouped, :mixed)
            # Transpose each half between grouped and mixed. Same pairs, same CPU split.
            t = k % half
            row, col = kind == :grouped ? (t % (half ÷ 32), t ÷ (half ÷ 32)) : divrem(t, 32)
            scale = row + 1 + (k ÷ half) * (half ÷ 32)
            visits = kind == :equal ? 32 : col == 0 ? 993 : 1
            x, y = visits * scale, scale
        elseif kind == :power
            x, y = k * 6364136223846793005 + 1, k % 128 - 1
        else
            x, y = k % 65, 0
        end
        a[k+1], b[k+1] = x, y
    end
end

function bench!(io, kind, n, a, b, ref, out)
    op = kind == :power ? 1 : kind == :pairs ? 2 : 0
    @assert 0 < n <= capacity
    @assert kind != :grid || isqrt(n)^2 == n
    @assert !(kind in (:mixed, :grouped, :equal)) || n % 2048 == 0
    inputs!(kind, a, b, n)
    # Populate both processes' mappings, warm the GPU and verify the two-worker map.
    reset!(ref, n)
    two!(io, op, a, b, ref, n)
    gpu!(op, n, a, b, out)
    check!(kind, n, a, b, ref, out)
    times = zeros(5, 4)
    for r in 1:5
        reset!(ref, n)
        times[r,1] = 1000 * @elapsed cpu!(op, a, b, ref, 1, n)
        times[r,3:4] = gpu!(op, n, a, b, out)
        check!(kind, n, a, b, ref, out)
        reset!(ref, n)
        times[r,2] = 1000 * @elapsed two!(io, op, a, b, ref, n)
        check!(kind, n, a, b, ref, out)
        println("PASS ", kind, " ", n, " ", r, " ", join(times[r,:], " "))
        flush(stdout)
    end
    med = sort(times, dims=1)[3,:]
    println("median ", kind, " ", n, " ", join(med, " "), " ", med[1] / 32)
    flush(stdout)
end

function runmaps(mode)
    println("Julia ", VERSION, " ", Sys.cpu_info()[1].model, " threads=", Threads.nthreads())
    @assert VERSION == v"1.14.0-rc1" && Threads.nthreads() == 1 && Int == Int64
    open(path, "w") do f
        truncate(f, 24 * capacity)
    end
    a, b, ref = arrays()
    out = Vector{Int64}(undef, capacity)
    @assert ccall((:prepare, lib), Cint, (Csize_t,), capacity) == 0
    try
        edges!(a, b, ref, out)
        mode == "edges" && return
        exe = joinpath(Sys.BINDIR, "julia")
        cmd = `$exe -O1 --startup-file=no --threads=1 $(@__FILE__) $lib $path $capacity worker`
        open(cmd, "r+") do io
            @assert readline(io) == "ready"
            println("ms: case N trial CPU1 CPU2 kernel with_copies [median adds CPU1/32]")
            cases = mode == "tails" ? (:uniform, :long128, :long32, :outliers) :
                (:grid, :equal, :grouped, :mixed, :power, :pairs, :uniform, :long128, :long32, :outliers)
            for kind in cases
                n = mode == "small" ? (kind == :grid ? 10000 : 8192) :
                    kind == :grid ? 100_000_000 : kind in (:equal, :grouped, :mixed) ? 2^24 : 2^20
                bench!(io, kind, n, a, b, ref, out)
            end
            println(io, "stop")
            flush(io)
        end
    finally
        @assert ccall((:release_buffers, lib), Cint, ()) == 0
    end
end

ARGS[4] == "worker" ? worker() : runmaps(ARGS[4])
