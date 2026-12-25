# Runs translated loops on the GPU: the same cut in Julia's code as for the block engine (`tr/run.jl`), with another machine behind it.
include("../tr/run.jl"); include("ptx.jl")
module Gpu
using ..Run, ..Lower, ..Ptx, ..Graph
import ..Run: Loop, raw, cooked, Failed, GaveUp
const CUDA = "libcuda.so.1"
check(r, what) = r == 0 || error("CUDA: $what gives $r")
macro cu(f, sig, args...); :(check(ccall(($(QuoteNode(f)), CUDA), Cint, $(esc(sig)), $(map(esc, args)...)), $(string(f)))); end
const CTX = Ref{Ptr{Cvoid}}(C_NULL)
function start()
    CTX[] == C_NULL || return; @cu cuInit (Cuint,) 0; d = Ref{Cint}(0); @cu cuDeviceGet (Ptr{Cint}, Cint) d 0; @cu cuCtxCreate_v2 (Ptr{Ptr{Cvoid}}, Cuint, Cint) CTX 0 d[]
end
alloc(n) = (p = Ref{UInt64}(0); @cu cuMemAlloc_v2 (Ptr{UInt64}, Csize_t) p max(n, 16); p[])
free(p) = @cu cuMemFree_v2 (UInt64,) p
up(d, h, n) = n == 0 || @cu cuMemcpyHtoD_v2 (UInt64, Ptr{Cvoid}, Csize_t) d h n
down(h, d, n) = n == 0 || @cu cuMemcpyDtoH_v2 (Ptr{Cvoid}, UInt64, Csize_t) h d n
copy_(d, s, n) = n == 0 || @cu cuMemcpyDtoD_v2 (UInt64, UInt64, Csize_t) d s n
sync() = @cu cuCtxSynchronize ()
struct Kernel; f::Ptr{Cvoid}; sites::Vector{Any}; reds::Vector{Any}; ncol::Int; written::Vector{Tuple{Int,Int}}; sizes::Vector{Int}; ptx::String; end
const KERNELS = IdDict{Any,Any}()
where_(l) = (k = get(KERNELS, l, nothing); k isa Kernel ? "GPU" : k === nothing ? "not reached" : "engine ($(k.why))")
const TIMES = zeros(3)       # seconds: moving in, on the GPU, moving out
const SINGLEPASS = Ref(true) # store at once and take back after an event, or first look for the event and then store
function build(l::Loop)
    u = l.piece.unit; whole = l.table[typemax(UInt64)]; ins = whole.prog.inputs; p = Lower.program(u, l.piece.loop, Run.OUTS[l])
    order = [[k for (k, x) in enumerate(ins) if x[1] !== :dim]; [k for (k, x) in enumerate(ins) if x[1] === :dim]]; slot = Dict{Any,Int}(Tuple(ins[k][1:2]) => j for (j, k) in enumerate(order))
    arrs = [[k for (k, a) in enumerate(u.arrs) if a.val === nothing]; [k for (k, a) in enumerate(u.arrs) if a.val !== nothing]]; amap = Dict(k => j for (j, k) in enumerate(arrs))
    ptx, sites, reds, ncol, e = Ptx.kernel(p, slot, amap); log = zeros(UInt8, 8192); m = Ref{Ptr{Cvoid}}(C_NULL); f = Ref{Ptr{Cvoid}}(C_NULL)
    opts = Cint[5, 6]; vals = Ptr{Cvoid}[pointer(log), Ptr{Cvoid}(length(log))]        # room for the assembler's complaints
    r = GC.@preserve log ccall((:cuModuleLoadDataEx, CUDA), Cint, (Ptr{Ptr{Cvoid}}, Cstring, Cuint, Ptr{Cint}, Ptr{Ptr{Cvoid}}), m, ptx, 2, opts, vals)
    r == 0 || (write("/dev/shm/lanes.bad.ptx", ptx); error("PTX: " * String(log[1:something(findfirst(==(0), log), 1)-1])))
    @cu cuModuleGetFunction (Ptr{Ptr{Cvoid}}, Ptr{Cvoid}, Cstring) f m[] "lanes"
    Kernel(f[], sites, reds, ncol, [(amap[a], a) for a in e.written], [Base.aligned_sizeof(u.arrs[k].T) for k in arrs], ptx)
end
const F(x) = reinterpret(Float64, x); const S(x) = reinterpret(Float32, x % UInt32); b64(x::Float64) = reinterpret(UInt64, x); b64(x::Float32) = UInt64(reinterpret(UInt32, x))
const FOLD = Dict{Symbol,Any}(:add => +, :sub => -, :mul => *, :and => &, :or => |, :xor => ⊻, :fadd => (a, b) -> b64(F(a) + F(b)), :fsub => (a, b) -> b64(F(a) - F(b)), :fmul => (a, b) -> b64(F(a) * F(b)),
    :fmin => (a, b) -> b64(min(F(a), F(b))), :fmax => (a, b) -> b64(max(F(a), F(b))), :hadd => (a, b) -> b64(S(a) + S(b)), :hsub => (a, b) -> b64(S(a) - S(b)), :hmul => (a, b) -> b64(S(a) * S(b)),
    :hmin => (a, b) -> b64(min(S(a), S(b))), :hmax => (a, b) -> b64(max(S(a), S(b))))
function fold(op::O, first_, x, cols, at, n, guard) where O
    for i in 1:n; guard != 0 && cols[guard+i] == 0 && continue; y = cols[at+i]; x = first_ ? op(x, y) : op(y, x); end; x
end
function launch(k::Kernel, bufs, from, n, mode)
    a = UInt64[bufs..., from, n, mode]                      # the last one is read as 32 bits
    GC.@preserve a begin
        ps = [pointer(a, i) for i in eachindex(a)]
        @cu cuLaunchKernel (Ptr{Cvoid}, Cuint, Cuint, Cuint, Cuint, Cuint, Cuint, Cuint, Ptr{Cvoid}, Ptr{Ptr{UInt64}}, Ptr{Cvoid}) k.f cld(n, 256) 1 1 256 1 1 0 C_NULL ps C_NULL
    end
end
function run(l::Loop, nin)
    start(); k = get!(() -> try build(l) catch e; e isa Graph.GiveUp ? e : rethrow() end, KERNELS, l); k isa Graph.GiveUp && return false; k = k::Kernel
    t0 = time_ns(); na = length(k.sizes); arrs = copy(l.arrs); lens = [Int(arrs[2j+2]) for j in 1:na]; bytes = lens .* k.sizes; olds = zeros(UInt64, na + 1); mem = UInt64[]
    new(n) = (p = alloc(n); push!(mem, p); p)
    try
        for j in 1:na; h = Ptr{Cvoid}(arrs[2j+1]); d = new(bytes[j]); up(d, h, bytes[j]); arrs[2j+1] = d; end
        for (j, _) in k.written; olds[j+1] = new(bytes[j]); copy_(olds[j+1], arrs[2j+1], bytes[j]); end
        N = clamp(maximum(lens; init=1024), 1024, 1 << 22); dins, darrs, dolds, dcarry, dcols, dfirst, douts = new(8nin), new(16na + 16), new(8na + 8), new(8length(k.reds)), new(8N * k.ncol), new(8), new(8max(length(l.outs), length(k.reds)))
        up(dins, pointer(l.ins), 8nin); up(darrs, pointer(arrs), 8length(arrs)); up(dolds, pointer(olds), 8length(olds)); bufs = (dins, darrs, dolds, dcarry, dcols, dfirst, douts)
        carry = zeros(UInt64, length(k.reds)); cols = zeros(UInt64, N * k.ncol); none = Ref(typemax(UInt64)); first_ = Ref(UInt64(0)); from = 0
        isempty(carry) || (launch(k, bufs, 0, 1, 3); sync(); down(pointer(carry), douts, 8length(carry))); sync(); t1 = time_ns(); TIMES[1] += (t1 - t0) / 1e9
        look(a, n, mode) = (GC.@preserve none up(dfirst, Base.unsafe_convert(Ptr{UInt64}, none), 8); launch(k, bufs, a, n, mode); sync(); GC.@preserve first_ down(Base.unsafe_convert(Ptr{UInt64}, first_), dfirst, 8); first_[])
        while true
            ev = SINGLEPASS[] ? look(from, N, 0) : (x = look(from, N, 1 << 8); x == typemax(UInt64) ? look(from, N, 0) : look(from, Int(x >> 16) - from + 1, 0)); hit = ev != typemax(UInt64); lane = hit ? Int(ev >> 16) : from + N
            if k.ncol > 0
                down(pointer(cols), dcols, 8length(cols)); c = 0       # the launch of `n` lanes keeps its columns `n` apart
                w = SINGLEPASS[] || !hit ? N : lane - from + 1
                for (r, (_, steps, guard)) in enumerate(k.reds)
                    g = guard === nothing ? 0 : (c += 1; (c - 1) * w); guarded = guard !== nothing; x = carry[r]
                    if length(steps) == 1; x = guarded ? foldg(FOLD[steps[1][1]], steps[1][2], x, cols, c * w, lane - from, g) : fold(FOLD[steps[1][1]], steps[1][2], x, cols, c * w, lane - from, 0)
                    else; for i in 1:lane-from; guarded && cols[g+i] == 0 && continue; for (q, (op, fst, _)) in enumerate(steps); y = cols[(c+q-1)*w+i]; x = fst ? FOLD[op](x, y) : FOLD[op](y, x); end; end; end
                    c += length(steps); carry[r] = x
                end
                up(dcarry, pointer(carry), 8length(carry))
            end
            hit || (from += N; continue)
            SINGLEPASS[] && lane + 1 < from + N && !isempty(k.written) && launch(k, bufs, lane + 1, from + N - lane - 1, 2)
            (what, x) = k.sites[ev&0xffff]; what in (:leave, :never) && !isempty(l.outs) && (launch(k, bufs, lane, 1, 1); sync(); down(pointer(l.outs), douts, 8length(l.outs)))
            sync(); t2 = time_ns(); TIMES[2] += (t2 - t1) / 1e9
            for (j, _) in k.written; down(Ptr{Cvoid}(l.arrs[2j+1]), arrs[2j+1], bytes[j]); end; TIMES[3] += (time_ns() - t2) / 1e9
            what === :fail && throw(Failed(x)); what === :giveup && throw(GaveUp(x)); return true
        end
    finally; foreach(free, mem); end
end
foldg(op, f, x, cols, at, n, g) = (for i in 1:n; cols[g+i] == 0 && continue; y = cols[at+i]; x = f ? op(x, y) : op(y, x); end; x)
end

@eval Run @generated function go(l::Loop{NI,NA,D,O}, xs::Tuple) where {NI,NA,D,O}
    b = Expr(:block); push!(b.args, :(ins = l.ins; arrs = l.arrs; outs = l.outs))
    for k in 1:NI; push!(b.args, :(ins[$k] = raw(xs[$k]))); end
    for (k, (a, d)) in enumerate(D); push!(b.args, :(ins[$(NI + k)] = $(fieldtype(xs, NI + a) <: Array ? :(size(xs[$(NI + a)], $d)) : :(length(xs[$(NI + a)]))) % UInt64)); end
    for k in 1:NA; push!(b.args, :(arrs[$(2k + 1)] = UInt(pointer(xs[$(NI + k)])); arrs[$(2k + 2)] = length(xs[$(NI + k)]) % UInt)); end
    # A nest that the GPU doesn't take goes to the block engine.
    call = :(@ccall LIB.lanes_run(l.m::Ptr{Cvoid}, ins::Ptr{UInt64}, l.first::Csize_t, $(NI + length(D))::Csize_t, arrs::Ptr{UInt}, outs::Ptr{UInt64}, l.regs::Ptr{UInt32}, $(fieldcount(O))::Csize_t)::Int64)
    push!(b.args, :(GC.@preserve xs (Main.Gpu.run(l, $(NI + length(D))) || (l.dec === nothing || decide!(l, $(NI + length(D))); st = $call; st == 0 || failed(l, st)))))
    push!(b.args, Expr(:tuple, [:(cooked($(T), outs[$k])) for (k, T) in enumerate(fieldtypes(O))]...)); b
end
