# Does Base lower alike under flisp and JuliaLowering? Lowers every top-level statement of Base's files (Compiler,
# JuliaSyntax and JuliaLowering too) with both, in one process, evaluates none, and compares: which fail, their warnings,
# boxes, methods, the globals they define and read, and the order of the calls in each body. Statements made by a
# top-level `@eval` loop are collected by running the loop with `@eval` replaced by a collector.
#
#   julia +1.14.0-rc1 --startup-file=no lower_base.jl OUT      # the records; a summary on standard output
#   python3 ../lower_base_order.py OUT                         # sorts the differences in call order
#
# It reads the files that ship with the running Julia, in the finished image, so it can't show a difference that
# only bootstrap would. The macro world is base_macro_world.jl's question.
using Logging
const JL = Base.JuliaLowering
struct Coll <: Logging.AbstractLogger; msgs::Vector{String}; end
Logging.min_enabled_level(::Coll) = Logging.Warn; Logging.shouldlog(::Coll, a...) = true; Logging.catch_exceptions(::Coll) = false
Logging.handle_message(c::Coll, l, m, a...; k...) = push!(c.msgs, string(m))
const SH = normpath(joinpath(Sys.BINDIR, "..", "share", "julia"))
mutable struct M; box::Int; meth::Int; defs::Set{Any}; refs::Set{Symbol}; oc::Int; end
M() = M(0, 0, Set{Any}(), Set{Symbol}(), 0)
hid(s) = occursin('#', String(s))
function walk(m::M, @nospecialize(x))
    if x isa Core.CodeInfo
        foreach(s -> walk(m, s), x.code)
    elseif x isa GlobalRef
        x.mod === Core && x.name === :Box ? (m.box += 1) : hid(x.name) || push!(m.refs, x.name)
    elseif x isa Expr
        if x.head === :method && length(x.args) == 3; m.meth += 1; end
        if x.head === :method && length(x.args) == 1; a = x.args[1]; a isa GlobalRef && !hid(a.name) && push!(m.defs, (:fn, nameof(a.mod), a.name)); end
        if x.head === :opaque_closure_method; m.oc += 1; end
        if x.head === :(=) && x.args[1] isa GlobalRef; push!(m.defs, (:set, nameof(x.args[1].mod), x.args[1].name)); end
        if x.head === :call && length(x.args) >= 3
            f = x.args[1]; n = f isa GlobalRef ? f.name : nothing
            if n in (:setglobal!, :declare_const, :declare_global)
                mo = x.args[2]; nm = x.args[3]; nm = nm isa QuoteNode ? nm.value : nm
                nm isa Symbol && !hid(nm) && mo isa Module && push!(m.defs, (n === :setglobal! ? :set : n === :declare_const ? :const : :decl, nameof(mo), nm))
            end
        end
        foreach(s -> walk(m, s), x.args)
    elseif x isa QuoteNode && (x.value isa Expr || x.value isa Core.CodeInfo); walk(m, x.value)
    elseif x isa AbstractVector; foreach(s -> walk(m, s), x)
    elseif x isa Core.ReturnNode; isdefined(x, :val) && walk(m, x.val)
    elseif x isa Core.GotoIfNot; walk(m, x.cond)
    elseif x isa Core.EnterNode; isdefined(x, :scope) && walk(m, x.scope)
    end
    nothing
end
function low(f)
    c = Coll(String[])
    r = with_logger(c) do
        try f()[1] catch e; Expr(:error, "THROWN " * first(sprint(showerror, e), 400)) end
    end
    r, c.msgs
end
# call order: for every CodeInfo, the names of the called functions in statement order (callee resolved through SSA/slots)
const SKIP = Set([:convert, :declare_global, :get_binding_type, :isa, :setglobal!, :declare_const, :typeassert, :_expr, :svec, :replace_captured_locals, :_typeof_captured_variable, :apply_type, :isdefined, :Box, :not_int, :getfield, :ifelse, :kwftype, :typeof, :kwcall, :diff_names, :TypeVar, :UnionAll, :tuple, :getglobal, :isdefinedglobal])
function seqs!(acc, @nospecialize(x))
    if x isa Core.CodeInfo
        v = Symbol[]
        function nameof_(f, d=0)
            f isa GlobalRef ? f.name : f isa Core.SSAValue && d < 5 ? (y = x.code[f.id]; y isa GlobalRef ? y.name : y isa Core.SlotNumber ? nameof_(y, d+1) : Symbol("?")) :
            f isa Core.SlotNumber ? (n = x.slotnames[f.id]; hid(n) ? Symbol("?") : n) : f isa Function || f isa Type ? Symbol("value") : f isa QuoteNode ? Symbol("value") : Symbol("?")
        end
        for st in x.code
            c = Meta.isexpr(st, :(=)) ? st.args[2] : st
            if Meta.isexpr(c, :call); n = nameof_(c.args[1]); (n in SKIP || hid(n)) || push!(v, n)
            elseif Meta.isexpr(c, :foreigncall) || Meta.isexpr(c, :new) || Meta.isexpr(c, :splatnew) || Meta.isexpr(c, :invoke) push!(v, c.head) end
            seqs!(acc, st)
        end
        push!(acc, v)
    elseif x isa Expr; foreach(y -> seqs!(acc, y), x.args)
    elseif x isa QuoteNode && (x.value isa Expr || x.value isa Core.CodeInfo); seqs!(acc, x.value)
    elseif x isa AbstractVector; foreach(y -> seqs!(acc, y), x)
    elseif x isa Core.ReturnNode; isdefined(x, :val) && seqs!(acc, x.val)
    end
end
const W = Base.get_world_counter()
nstmt = 0; nbad = 0; nev = 0
const out = open(ARGS[1], "w")
const records = Dict{String,Int}()
say(a...) = (k = strip(first(split(string(a[1]), ' '))); records[k] = get(records, k, 0) + 1; println(out, a...))
one1(s) = replace(first(s, 330), '\n' => "\\n")
function cmp(mod, st, ex, loc, tag)
    global nstmt, nbad
    ex isa Expr || return
    nstmt += 1
    a, wa = low(() -> Base.fl_lower(mod, ex, W, true, loc))
    b, wb = low(() -> JL._core_lowering_hook(mod, st === nothing ? ex : st, W, true, loc))
    src = one1(string(Base.remove_linenums!(copy(ex))))
    ea = Meta.isexpr(a, :error); eb = Meta.isexpr(b, :error)
    where_ = "$(mod) $(basename(string(loc.file))):$(loc.line) $tag"
    if ea || eb
        if ea != eb; nbad += 1; say("ERRDIFF ", where_, "\n   src ", src, "\n   FL ", ea ? one1(string(a.args[1])) : "ok", "\n   JL ", eb ? one1(string(b.args[1])) : "ok"); 
        else say("BOTHERR ", where_, "\n   src ", src, "\n   FL ", one1(string(a.args[1])), "\n   JL ", one1(string(b.args[1]))); end
        return
    end
    if length(wa) != length(wb); say("WARNDIFF ", where_, "\n   src ", src, "\n   FL ", one1(join(wa, " | ")), "\n   JL ", one1(join(wb, " | "))); end
    if Meta.isexpr(a, :toplevel) || Meta.isexpr(b, :toplevel); say("TOPLEVEL ", where_, " FL ", Meta.isexpr(a, :toplevel), " JL ", Meta.isexpr(b, :toplevel), "  ", first(src, 100)); return; end
    ma = M(); walk(ma, a); mb = M(); walk(mb, b)
    ma.box != mb.box && say("BOXDIFF ", where_, " FL ", ma.box, " JL ", mb.box, "\n   src ", src)
    ma.box > 0 && ma.box == mb.box && say("BOXSAME ", where_, " ", ma.box)
    ma.meth != mb.meth && say("METHDIFF ", where_, " FL ", ma.meth, " JL ", mb.meth, "\n   src ", src)
    sa = Any[]; seqs!(sa, a); sb = Any[]; seqs!(sb, b); filter!(!isempty, sa); filter!(!isempty, sb)
    da = copy(sa); db = Any[]; for v in sb; i = findfirst(==(v), da); i === nothing ? push!(db, v) : deleteat!(da, i); end
    if !(isempty(da) && isempty(db)); say("SEQDIFF ", where_, "\n   src ", src, "\n   FL ", string(da), "\n   JL ", string(db)); end
    ma.oc != mb.oc && say("OCDIFF ", where_, " FL ", ma.oc, " JL ", mb.oc, "\n   src ", src)
    na = Set((d[1] === :fn ? :fn : :g, d[2], d[3]) for d in ma.defs); nb = Set((d[1] === :fn ? :fn : :g, d[2], d[3]) for d in mb.defs)
    na != nb && say("DEFDIFF ", where_, "\n   FL only ", collect(setdiff(na, nb)), "\n   JL only ", collect(setdiff(nb, na)), "\n   src ", src)
    HELP = [:convert, :declare_global, :get_binding_type, :isa, :setglobal!, :Function, :_setsuper!, :_structtype, :_typebody!, :declare_const, :TypeVar, :ifelse, :kwftype, :kwcall, :_expr, :eval, :svec, :_eval_import, :_eval_using, :Any, :TypeEqOf, :GeneratedFunctionStub, :QuoteNode, :fieldtype, :Type, :typeof]
    ra = setdiff(ma.refs, mb.refs, HELP); rb = setdiff(mb.refs, ma.refs, HELP)
    (isempty(ra) && isempty(rb)) || say("REFDIFF ", where_, " FL only ", sort!(collect(ra)), " JL only ", sort!(collect(rb)), "\n   src ", src)
end
const collected = Any[]
collectx(m, x) = (push!(collected, (m, x)); nothing)
hasev(x) = x isa Expr && ((x.head === :macrocall && (x.args[1] === Symbol("@eval"))) || (x.head !== :quote && any(hasev, x.args)))
function repl(mod, x)
    x isa Expr || return x
    if x.head === :macrocall && x.args[1] === Symbol("@eval")
        a = x.args[3:end]
        return length(a) == 1 ? Expr(:call, collectx, mod, Expr(:quote, a[1])) : Expr(:call, collectx, a[1], Expr(:quote, a[2]))
    end
    x.head === :quote && return x
    Expr(x.head, Any[repl(mod, a) for a in x.args]...)
end
function item(mod, st, ex, loc, tag="")
    global nev
    # A documented module is `@doc "…" module M … end`: go into it, or its contents are compared as one lump
    if Meta.isexpr(ex, :macrocall) && Meta.isexpr(ex.args[end], :module)
        return item(mod, st === nothing ? nothing : st[numchildren_(st)], ex.args[end], loc, tag)
    end
    if Meta.isexpr(ex, :module)
        nm = ex.args[2]; sub = try getglobal(mod, nm) catch; nothing end
        sub isa Module || (say("NOMOD ", mod, " ", nm); return)
        b = st === nothing ? nothing : st[numchildren_(st)]
        return items(sub, b, ex.args[end], loc, tag)
    elseif Meta.isexpr(ex, :toplevel) || (Meta.isexpr(ex, :macrocall) && false)
        return items(mod, st, ex, loc, tag)
    end
    if hasev(ex)
        nev += 1
        empty!(collected)
        try Core.eval(mod, repl(mod, ex)) catch e; say("EVALFAIL ", mod, " ", loc, " ", one1(sprint(showerror, e)), "\n   src ", one1(string(ex))); end
        cs = copy(collected)
        for (m, x) in cs; m isa Module && item(m, nothing, x, loc, "@eval"); end
        # also compare the lowering of the loop itself
    end
    cmp(mod, st, ex, loc, tag)
end
numchildren_(st) = length(Base.children(st))
function items(mod, st, ex, loc, tag="")
    exs = Any[]; l = loc
    for a in ex.args
        a isa LineNumberNode ? (l = LineNumberNode(a.line, a.file === nothing ? loc.file : a.file)) : push!(exs, (a, l))
    end
    sts = st === nothing ? nothing : [c for c in Base.children(st) if !(Base.head(c) === :value && c.value isa LineNumberNode)]
    if sts !== nothing && length(sts) != length(exs); say("STMISMATCH ", mod, " ", loc, " ", length(sts), " ", length(exs)); sts = nothing; end
    for (i, (a, ll)) in enumerate(exs); item(mod, sts === nothing ? nothing : sts[i], a, ll, tag); end
end
if "selftest" in ARGS
    T = Module(:T); Core.set_edition(T, (1, 14))
    items(T, nothing, Meta.parseall("""
    a, b, c = 1, 2
    function f(); x = 1; g = () -> (x += 1); g(); x; end
    for i in 1:0; global function f() 1 end; end
    macro_free(x) = x
    f(a) = (global a = 1; a)
    x = _
    """; filename="self.jl", mod=T), LineNumberNode(1, :self))
end
const files = Tuple{Module,String}[(Core, joinpath(SH, "base", "boot.jl"))]
for (m, f) in Base._included_files
    occursin("/stdlib/", f) && !("stdlib" in ARGS) && continue
    f2 = replace(f, r"^.*/julia-ci/(base/\.\./)?usr/share/julia/" => SH * "/", r"^.*/julia-ci/base/" => joinpath(SH, "base") * "/")
    f2 = replace(f2, r"^.*/julia-ci/(Compiler|JuliaSyntax|JuliaLowering)/" => s"@@\1/"); f2 = replace(f2, "@@" => SH * "/")
    isfile(f2) || (say("NOFILE ", f); continue)
    f2 in last.(files) || push!(files, (m, f2))
end
for (m, f) in files
    code = read(f, String)
    ex = Meta.parseall(code; filename=f, mod=m)
    any(a -> Meta.isexpr(a, (:error, :incomplete)), ex.args) && error("not parsed: ", f)
    st = try Meta.parseall(code; filename=f, mod=m, type=Base.Syntax) catch; nothing end
    items(m, st, ex, LineNumberNode(1, Symbol(f)))
    flush(out)
end
say("TOTAL files ", length(files), " statements ", nstmt, " eval-loops ", nev, " errdiff ", nbad)
close(out)
println(length(files), " files, ", nstmt, " statements lowered by both, ", nev, " of them loops or blocks with `@eval`")
println("records: ", join((string(k, " ", v) for (k, v) in sort!(collect(records)) if k != "TOTAL"), ", "))
