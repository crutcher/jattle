# The same graph that the block engine's program is made from, printed as PTX: a lane is a turn of the outermost loop, and runs as ordinary scalar
# code with its own inner loops. A turn that fails, leaves or gives up is an event; the first one, by lane, is found with an atomic minimum.
module Ptx
using ..Graph, ..Lower, ..Gen
import ..Graph: GiveUp, giveup
import ..Gen: node, loop, inside, items, outsof, whichof, livephis, needs
using ..Lower: isconst, cval

mutable struct E; g::Any; B::Int; out::Vector{String}; memo::Vector{Dict{Int,String}}; r::Int; p::Int; s::Int; lab::Int; slot::Dict{Any,Int}; amap::Dict{Int,Int}; sites::Vector{Any}; reds::Vector{Any}; written::Set{Int}; left::String; end
o!(e, x) = push!(e.out, "  " * x * ";"); label!(e, l) = push!(e.out, l * ":")
r!(e) = "%r$(e.r += 1)"; p!(e) = "%p$(e.p += 1)"; s!(e) = "%s$(e.s += 1)"; l!(e) = "\$L$(e.lab += 1)"
find(e, i) = (for d in Iterators.reverse(e.memo); haskey(d, i) && return d[i]; end; nothing)
site!(e, x) = (push!(e.sites, x); length(e.sites))

const F2 = Dict(:fadd => "add.rn", :fsub => "sub.rn", :fmul => "mul.rn", :fdiv => "div.rn")
const F1 = Dict(:fneg => "neg", :fabs => "abs", :fsqrt => "sqrt.rn")
const ROUND = Dict(:ffloor => "cvt.rmi", :fceil => "cvt.rpi", :ftrunc => "cvt.rzi", :frint => "cvt.rni")
const FC = Dict(:flt => "lt", :fle => "le", :feq => "eq", :fne => "neu")
const I2 = Dict(:add => "add.s64", :sub => "sub.s64", :mul => "mul.lo.s64", :and => "and.b64", :or => "or.b64", :xor => "xor.b64", :sdiv => "div.s64", :udiv => "div.u64", :srem => "rem.s64", :urem => "rem.u64")
const IC = Dict(:eq => "eq.s64", :ne => "ne.s64", :slt => "lt.s64", :sle => "le.s64", :ult => "lt.u64", :ule => "le.u64")
"The name of an operation on `Float32` as one on `Float64`, or `nothing`."
single(op) = (s = string(op); op === :hma ? :fma : s[1] == 'h' && haskey(NAMES64, Symbol('f', s[2:end])) ? Symbol('f', s[2:end]) : nothing)
const NAMES64 = Dict(k => 1 for k in [collect(keys(F2)); collect(keys(F1)); collect(keys(ROUND)); collect(keys(FC)); :fmin; :fmax; :fcopysign])

function val(e, i)
    v = find(e, i); v === nothing || return v
    x = node(e.g, i); v = emit(e, i, x); e.memo[end][i] = v; v
end
function emit(e, i, x)
    op = x.op
    if isconst(e.g.p, i); c = cval(e.g.p, i)
        if x.bool; p = p!(e); o!(e, "setp.eq.u32 $p, 0, $(c == 1 ? 0 : 1)"); return p; end
        d = r!(e); o!(e, "mov.b64 $d, 0x$(string(c; base=16))"); return d
    elseif op in (:input, :dim)
        d = r!(e); o!(e, "ld.global.u64 $d, [%ins+$(8 * (e.slot[(op, x.imm)] - 1))]"); x.bool || return d
        p = p!(e); o!(e, "setp.ne.s64 $p, $d, 0"); return p
    elseif op in (:phi, :out, :which); giveup("the value $op $(x.imm) isn't there yet")
    elseif op === :load
        a, off, esz, _, w = x.imm; j = val(e, x.args[1]); d = r!(e); q = p!(e); t = r!(e); u = r!(e); n = r!(e)
        o!(e, "ld.global.u64 $t, [%arrs+$(16 * e.amap[a])]"); o!(e, "ld.global.u64 $n, [%arrs+$(16 * e.amap[a] + 8)]")
        o!(e, "setp.lt.u64 $q, $j, $n"); o!(e, "mad.lo.s64 $u, $j, $esz, $t"); o!(e, "mov.b64 $d, 0"); push!(e.out, "  @$q ld.global.u$(8w) $d, [$u+$off];"); return d
    end
    a = String[val(e, k) for k in x.args]
    if x.bool
        p = p!(e)
        if op === :band; o!(e, "and.pred $p, $(a[1]), $(a[2])")
        elseif op === :bor; o!(e, "or.pred $p, $(a[1]), $(a[2])")
        elseif op === :bxor; o!(e, "xor.pred $p, $(a[1]), $(a[2])")
        elseif op === :bnot; o!(e, "not.pred $p, $(a[1])")
        elseif haskey(IC, op); o!(e, "setp.$(IC[op]) $p, $(a[1]), $(a[2])")
        elseif haskey(FC, op); o!(e, "setp.$(FC[op]).f64 $p, $(a[1]), $(a[2])")
        elseif single(op) !== nothing && haskey(FC, single(op)); b = low.(Ref(e), a); o!(e, "setp.$(FC[single(op)]).f32 $p, $(b[1]), $(b[2])")
        elseif op in (:sadd_o, :ssub_o); r, t, u = r!(e), r!(e), r!(e); o!(e, "$(op === :sadd_o ? "add" : "sub").s64 $r, $(a[1]), $(a[2])")
            o!(e, "xor.b64 $t, $(a[1]), $(op === :sadd_o ? r : a[2])"); o!(e, "xor.b64 $u, $(op === :sadd_o ? a[2] : a[1]), $r"); o!(e, "and.b64 $t, $t, $u"); o!(e, "setp.lt.s64 $p, $t, 0")
        elseif op === :smul_o; h, l = r!(e), r!(e); o!(e, "mul.hi.s64 $h, $(a[1]), $(a[2])"); o!(e, "mul.lo.s64 $l, $(a[1]), $(a[2])"); o!(e, "shr.s64 $l, $l, 63"); o!(e, "setp.ne.s64 $p, $h, $l")
        elseif op === :uadd_o; r = r!(e); o!(e, "add.s64 $r, $(a[1]), $(a[2])"); o!(e, "setp.lt.u64 $p, $r, $(a[1])")
        elseif op === :usub_o; o!(e, "setp.lt.u64 $p, $(a[1]), $(a[2])")
        elseif op === :umul_o; h = r!(e); o!(e, "mul.hi.u64 $h, $(a[1]), $(a[2])"); o!(e, "setp.ne.s64 $p, $h, 0")
        else giveup("the condition $op on the GPU"); end
        return p
    end
    d = r!(e)
    if haskey(I2, op); o!(e, "$(I2[op]) $d, $(a[1]), $(a[2])")
    elseif op in (:shl, :lshr, :ashr); t, s = r!(e), s!(e); o!(e, "min.u64 $t, $(a[2]), 64"); o!(e, "cvt.u32.u64 $s, $t"); o!(e, "$(op === :shl ? "shl.b64" : op === :lshr ? "shr.u64" : "shr.s64") $d, $(a[1]), $s")
    elseif op === :ctpop; s = s!(e); o!(e, "popc.b64 $s, $(a[1])"); o!(e, "cvt.u64.u32 $d, $s")
    elseif op === :ctlz; s = s!(e); o!(e, "clz.b64 $s, $(a[1])"); o!(e, "cvt.u64.u32 $d, $s")
    elseif op === :cttz; s, t = s!(e), r!(e); o!(e, "brev.b64 $t, $(a[1])"); o!(e, "clz.b64 $s, $t"); o!(e, "cvt.u64.u32 $d, $s")
    elseif op === :bitrev; o!(e, "brev.b64 $d, $(a[1])")
    elseif op === :select; o!(e, "selp.b64 $d, $(a[2]), $(a[3]), $(a[1])")
    elseif op === :b2i; o!(e, "selp.b64 $d, 1, 0, $(a[1])")
    elseif op === :sitofp; o!(e, "cvt.rn.f64.s64 $d, $(a[1])")
    elseif op === :uitofp; o!(e, "cvt.rn.f64.u64 $d, $(a[1])")
    elseif op in (:sitofh, :uitofh); s = s!(e); o!(e, "cvt.rn.f32.$(op === :sitofh ? "s" : "u")64 $s, $(a[1])"); o!(e, "cvt.u64.u32 $d, $s")
    elseif op in (:fptosi, :fptoui); o!(e, "cvt.rzi.$(op === :fptosi ? "s" : "u")64.f64 $d, $(a[1])")
    elseif op in (:hptosi, :hptoui); o!(e, "cvt.rzi.$(op === :hptosi ? "s" : "u")64.f32 $d, $(low(e, a[1]))")
    elseif op === :fpext; o!(e, "cvt.f64.f32 $d, $(low(e, a[1]))")
    elseif op === :fptrunc; s = s!(e); o!(e, "cvt.rn.f32.f64 $s, $(a[1])"); o!(e, "cvt.u64.u32 $d, $s")
    elseif op === :fma || haskey(NAMES64, op); float!(e, op, "f64", d, a)
    elseif single(op) !== nothing; s = s!(e); float!(e, single(op), "f32", s, low.(Ref(e), a)); o!(e, "cvt.u64.u32 $d, $s")
    else giveup("the operation $op on the GPU"); end
    d
end
low(e, r) = (s = s!(e); o!(e, "cvt.u32.u64 $s, $r"); s)
function float!(e, op, t, d, a)
    if haskey(F2, op); o!(e, "$(F2[op]).$t $d, $(a[1]), $(a[2])")
    elseif haskey(F1, op); o!(e, "$(F1[op]).$t $d, $(a[1])")
    elseif haskey(ROUND, op); o!(e, "$(ROUND[op]).$t.$t $d, $(a[1])")
    elseif op === :fma; o!(e, "fma.rn.$t $d, $(a[1]), $(a[2]), $(a[3])")
    elseif op === :fcopysign; o!(e, "copysign.$t $d, $(a[2]), $(a[1])")
    else      # Julia's `min` and `max` give a NaN if there is one; PTX's give the other number
        p = p!(e); o!(e, "$(op === :fmin ? "min" : "max").$t $d, $(a[1]), $(a[2])")
        for x in (a[2], a[1]); o!(e, "testp.notanumber.$t $p, $x"); o!(e, "selp.b$(t[2:3]) $d, $x, $d, $p"); end
    end
end
"One condition for a guard; `nothing` if it always holds."
function cond(e, c)
    r = nothing
    for (i, want) in c
        p = val(e, i); want || (q = p!(e); o!(e, "not.pred $q, $p"); p = q)
        r = r === nothing ? p : (q = p!(e); o!(e, "and.pred $q, $r, $p"); q)
    end
    r
end
event!(e, code) = (t = r!(e); u = r!(e); o!(e, "shl.b64 $t, %lane, 16"); o!(e, "or.b64 $t, $t, $code"); o!(e, "atom.global.min.u64 $u, [%first], $t"))

function item!(e, l, it, exit_, regs)
    if it.kind === :loop; loop!(e, it.what); return; end
    if it.kind === :leave
        vs = [(d, val(e, node(e.g, i).args[1])) for (i, d) in regs if node(e.g, i).op === :out]
        c = cond(e, it.guard); skip = l!(e); c === nothing || push!(e.out, "  @!$c bra $skip;")
        for (d, v) in vs; o!(e, d[2] == 'p' ? "or.pred $d, $v, $v" : "mov.b64 $d, $v"); end
        for (i, d) in regs; node(e.g, i).op === :which && o!(e, "setp.eq.u32 $d, $(it.what), $(node(e.g, i).imm[2])"); end
        l == e.B && event!(e, site!(e, (:leave, it.what)))
        o!(e, "bra $exit_"); label!(e, skip)
    elseif it.kind in (:fail, :giveup)
        c = cond(e, it.guard); skip = l!(e); c === nothing || push!(e.out, "  @!$c bra $skip;")
        event!(e, site!(e, (it.kind, it.what))); o!(e, "ret"); label!(e, skip)
    else
        a, idx, vs, esz, _ = it.what; c = cond(e, it.guard); j = val(e, idx); v = [(b, val(e, x), w) for (b, x, w) in vs]
        skip = l!(e); c === nothing || push!(e.out, "  @!$c bra $skip;")
        n, t, u, q = r!(e), r!(e), r!(e), p!(e); o!(e, "ld.global.u64 $n, [%arrs+$(16 * e.amap[a] + 8)]"); o!(e, "setp.lt.u64 $q, $j, $n"); push!(e.out, "  @!$q bra $skip;")
        o!(e, "ld.global.u64 $t, [%arrs+$(16 * e.amap[a])]"); o!(e, "mad.lo.s64 $u, $j, $esz, $t")
        # Taking back: the lanes after the first event store what was there before.
        w0, u0 = r!(e), r!(e); o!(e, "ld.global.u64 $w0, [%olds+$(8 * e.amap[a])]"); o!(e, "mad.lo.s64 $u0, $j, $esz, $w0")
        for (b, x, w) in v
            y = r!(e); push!(e.out, "  @%undo ld.global.u$(8w) $y, [$u0+$b];"); push!(e.out, "  @!%undo mov.b64 $y, $x;"); push!(e.out, "  @!%final st.global.u$(8w) [$u+$b], $y;")
        end
        label!(e, skip)
    end
end
function loop!(e, l)
    g = e.g; L = loop(g, l); isempty(g.p.u.loops[l].calls) || giveup("a recursion on the GPU")
    foreach(i -> val(e, i), needs(g, l)); ks = livephis(g, l); init = [val(e, L.init[k]) for k in ks]
    regs = Any[(i, node(g, i).bool ? p!(e) : r!(e)) for i in [outsof(g, l); whichof(g, l)]]
    for (i, d) in regs; o!(e, d[2] == 'p' ? "setp.eq.u32 $d, 0, 1" : "mov.b64 $d, 0"); end
    c = cond(e, L.guard); done = l!(e); head = l!(e); c === nothing || push!(e.out, "  @!$c bra $done;")
    fs = [node(g, L.phi[k]).bool ? p!(e) : r!(e) for k in ks]; mv(d, v) = o!(e, d[2] == 'p' ? "or.pred $d, $v, $v" : "mov.b64 $d, $v")
    foreach(mv, fs, init); label!(e, head); push!(e.memo, Dict{Int,String}(L.phi[k] => f for (k, f) in zip(ks, fs)))
    # Lanes after the last turn work on what isn't there, and might never end.
    q = p!(e); o!(e, "sub.s64 %fuel, %fuel, 1"); o!(e, "setp.lt.s64 $q, %fuel, 0"); ok = l!(e); push!(e.out, "  @!$q bra $ok;"); event!(e, site!(e, (:giveup, "a lane that takes too long"))); o!(e, "ret"); label!(e, ok)
    for it in sort(items(g, l); by=it -> it.seq); item!(e, l, it, done, regs); end
    nx = [val(e, L.next[k]) for k in ks]; ts = [f[2] == 'p' ? p!(e) : r!(e) for f in fs]; foreach(mv, ts, nx); foreach(mv, fs, ts); o!(e, "bra $head")
    pop!(e.memo); label!(e, done); for (i, d) in regs; e.memo[end][i] = d; end
end

"How a value goes from turn to turn: `(:affine, step)`, or `(:fold, steps, guard)` with `steps` of (operation, running value first, other)."
function carried(g, B, k)
    L = loop(g, B); f = L.phi[k]; x = node(g, L.next[k]); all_ = Set(L.phi[j] for j in livephis(g, B)); seen = Dict{Int,Bool}()
    free(i) = get!(seen, i) do; i in all_ && return !isaffine(g, B, i); y = node(g, i); y.op in (:phi, :const) && return false; inside(g.p, y.scope, B) || return false; y.op === :out ? any(j -> free(j), needs(g, y.imm)) : any(free, y.args); end
    x.op === :add && f in x.args && (u = x.args[x.args[1] == f ? 2 : 1]; !inside(g.p, node(g, u).scope, B)) && !(x.bool) && return (:affine, u)
    function steps(i)
        i == f && return Any[]; y = node(g, i); y.op in Gen.FOLDS || return nothing
        for (a, b, first_) in ((y.args[1], y.args[2], true), (y.args[2], y.args[1], false)); free(b) && continue; s = steps(a); s === nothing || return push!(s, (y.op, first_, b)); end
        nothing
    end
    s = steps(L.next[k]); s === nothing || return (:fold, s, nothing)
    if x.op === :select && !free(x.args[1])
        for (a, b, want) in ((x.args[2], x.args[3], true), (x.args[3], x.args[2], false)); b == f || continue; s = steps(a); s === nothing || return (:fold, s, (x.args[1], want)); end
    end
    giveup("each turn needs the last")
end
isaffine(g, B, i) = (L = loop(g, B); k = node(g, i).imm[2]; x = node(g, L.next[k]); x.op === :add && i in x.args && !inside(g.p, node(g, x.args[x.args[1] == i ? 2 : 1]).scope, B))

"PTX for the loop `p.top`, and what its events mean."
function kernel(p, slot, amap)
    B = p.top; g = Gen.G(p, Dict{String,Int}(), B); Gen.liveness!(g); L = loop(g, B)
    loads = Set(node(g, i).imm[1] for i in g.live if node(g, i).op === :load && inside(p, node(g, i).scope, B)); isempty(intersect(loads, L.writes)) || giveup("reads an array that it writes")
    e = E(g, B, String[], [Dict{Int,String}()], 0, 0, 0, 0, slot, amap, Any[], Any[], L.writes, "")
    foreach(i -> val(e, i), needs(g, B)); regs = Any[(i, node(g, i).bool ? p!(e) : r!(e)) for i in [outsof(g, B); whichof(g, B)]]
    c = cond(e, L.guard); skip = l!(e); c === nothing || push!(e.out, "  @!$c bra $skip;"); push!(e.memo, Dict{Int,String}())
    for k in livephis(g, B)
        how = carried(g, B, k); f = L.phi[k]
        if how[1] === :affine; d = r!(e); o!(e, "mad.lo.s64 $d, %lane, $(val(e, how[2])), $(val(e, L.init[k]))"); e.memo[end][f] = d
        else; push!(e.reds, (k, how[2], how[3])); d = r!(e); o!(e, "ld.global.u64 $d, [%carry+$(8 * (length(e.reds) - 1))]"); node(g, f).bool && giveup("a condition that goes from turn to turn"); e.memo[end][f] = d; end
    end
    for (j, (k, _, _)) in enumerate(e.reds); push!(e.out, "  @%init st.global.u64 [%outs+$(8 * (j - 1))], $(val(e, L.init[k]));"); end; push!(e.out, "  @%init ret;")
    for it in sort(items(g, B); by=it -> it.seq); item!(e, B, it, "\$left", regs); end
    # What this lane adds to the running values; the host adds in the order of the lanes.
    col = 0
    for (k, steps, guard) in e.reds
        if guard !== nothing; q = val(e, guard[1]); t = r!(e); o!(e, "selp.b64 $t, $(guard[2] ? 1 : 0), $(guard[2] ? 0 : 1), $q"); column!(e, col, t); col += 1; end
        for (_, _, b) in steps; column!(e, col, val(e, b)); col += 1; end
    end
    o!(e, "ret"); label!(e, skip); event!(e, site!(e, (:never, 0))); for (i, d) in regs; o!(e, d[2] == 'p' ? "setp.eq.u32 $d, 0, 1" : "mov.b64 $d, 0"); end
    label!(e, "\$left"); push!(e.out, "  @!%final ret;"); pop!(e.memo); for (i, d) in regs; e.memo[end][i] = d; end
    # What the code after the loop needs. A lane that never entered the loop has the same way out.
    for (k, i) in enumerate(p.outs); v = val(e, i); if v[2] == 'p'; t = r!(e); o!(e, "selp.b64 $t, 1, 0, $v"); v = t; end; o!(e, "st.global.u64 [%outs+$(8 * (k - 1))], $v"); end
    o!(e, "ret")
    head = """
.version 7.8
.target sm_89
.address_size 64
.visible .entry lanes(.param .u64 a0, .param .u64 a1, .param .u64 a2, .param .u64 a3, .param .u64 a4, .param .u64 a5, .param .u64 a6, .param .u64 a7, .param .u64 a8, .param .u32 a9) {
  .reg .b64 %r<$(e.r + 1)>; .reg .pred %p<$(e.p + 1)>; .reg .b32 %s<$(e.s + 1)>; .reg .b64 %ins, %arrs, %olds, %carry, %cols, %first, %outs, %lane, %n, %here, %fuel; .reg .b32 %x, %y, %z; .reg .pred %final, %undo, %init, %over;
  ld.param.u64 %ins, [a0]; ld.param.u64 %arrs, [a1]; ld.param.u64 %olds, [a2]; ld.param.u64 %carry, [a3]; ld.param.u64 %cols, [a4]; ld.param.u64 %first, [a5]; ld.param.u64 %outs, [a6];
  mov.u32 %x, %ctaid.x; mov.u32 %y, %ntid.x; mov.u32 %z, %tid.x; mad.lo.u32 %x, %x, %y, %z; cvt.u64.u32 %here, %x;
  ld.param.u64 %n, [a8]; setp.ge.u64 %over, %here, %n; @%over ret; ld.param.u64 %lane, [a7]; add.s64 %lane, %lane, %here;
  ld.param.u32 %z, [a9]; setp.eq.u32 %final, %z, 1; setp.eq.u32 %undo, %z, 2; setp.eq.u32 %init, %z, 3; mov.b64 %fuel, 100000000;
"""
    head * join(e.out, "\n") * "\n}\n", e.sites, e.reds, col, e
end
column!(e, col, v) = (t = r!(e); u = r!(e); o!(e, "mad.lo.s64 $t, %n, $(8col), %cols"); o!(e, "mad.lo.s64 $u, %here, 8, $t"); push!(e.out, "  @!%undo st.global.u64 [$u], $v;"))
end
