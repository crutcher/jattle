# Where a run's steps are: julia -O1 --startup-file=no trace.jl [-dN] 'gcd(12, 18)'
# One line for each statement down to call depth N (1 is the function itself): the number of steps BEFORE it, depth, body in
# Image.antt, pc, the statement, and the value it gave. `?` marks a place where a value decides how the kernel goes on.
include("KBoot.jl")
d = 1; as = copy(ARGS); if startswith(as[1], "-d"); d = parse(Int, popfirst!(as)[3:end]); end
ex = Meta.parse(as[1]); f = Core.eval(Base, ex.args[1]); args = map(a -> Core.eval(Base, a), ex.args[2:end])
where_(m) = string(m.name, " ", basename(string(m.file)), ":", m.line)
const bodyof = Dict{String,Int}()
let ls = readlines(joinpath(@__DIR__, "../antt/src/Image.antt")), name = ""
    for l in ls
        startswith(l, "-- ") && (name = strip(split(l[4:end], "   ")[1])); m = match(r"^abbrev pub body_(\d+) :", l); m === nothing || (bodyof[name] = parse(Int, m[1]))
    end
end
const DECIDES = Any[Core.ifelse, Core.Intrinsics.checked_sdiv_int, Core.Intrinsics.checked_srem_int, Core.Intrinsics.sdiv_int, Core.Intrinsics.sub_float, Core.Intrinsics.fptosi]
function go(f, args, d)
    st = KBoot.start(f, args...); open_ = Tuple{Int,Int,String}[]; out = Dict{Int,String}()
    line(k, dep, b, pc, s, q) = string(lpad(k, 6), " ", "  "^(dep - 1), "body_", b, " pc ", pc, q ? " ? " : "   ", replace(string(s), "\n" => " "))
    while !st.done
        fr = st.frames[end]; dep = length(st.frames); k = st.steps; pc = fr.pc; s = fr.c.ci.code[pc]
        r = s isa Expr && s.head === :(=) ? s.args[2] : s
        g = r isa Expr && r.head === :call ? (try KBoot.ev(fr, r.args[1]) catch; nothing end) : nothing
        dep <= d && push!(open_, (k, dep, line(k, dep, get(bodyof, where_(fr.c.m), 0), pc, s, r isa Core.GotoIfNot || any(x -> x === g, DECIDES))))
        KBoot.step!(st)
        while !isempty(open_) && (st.done || length(st.frames) < open_[end][2] || length(st.frames) == open_[end][2])
            (k0, dep0, t) = pop!(open_); v = st.done && dep0 == 1 ? (st.failed ? "raises $(typeof(st.val))" : repr(st.val)) : dep0 == length(st.frames) && !(r isa Core.GotoNode || r isa Core.GotoIfNot) ? (try first(repr(st.frames[end].ssa[st.frames[end].pc-1]), 60) catch; "" end) : ""
            out[k0] = string(t, "   => ", v)
        end
    end
    foreach(k -> println(out[k]), sort!(collect(keys(out)))); println("steps ", st.steps, st.failed ? " raises $(typeof(st.val))" : " gives $(repr(st.val))")
end
go(f, args, d)
