# Does Base depend on flisp's macro world? Under flisp each macro runs in the latest world, and under
# JuliaLowering in the world its statement started in (macro_worlds.jl). The two can differ only in a statement
# where a macro's body changes the world while it expands (it defines a method, a type, a const or a new
# global), and a later macro of the same statement reads that.
#
#   JULIA_SRC=<a checkout or export at v1.14.0-rc1> julia +1.14.0-rc1 --startup-file=no base_macro_world.jl
#
# 1. By reading: the macro definitions in `boot.jl` and `Base.jl`'s include closure whose body, outside its
#    quotes, evaluates or defines: directly, and through the helper functions it calls.
# 2. By running: every macro call in the closure is expanded in its own module under flisp, and the world
#    counter is read before and after. A call that moves it is listed.
# 3. The statements with two or more macro calls, one of which can move the world.
const SRC = joinpath(get(ENV, "JULIA_SRC", "../julia"), "base")

# --- The closure: every (file, module path, top-level statement) ---------------------------------------
struct Stmt; file::String; line::Int; mod::Vector{Symbol}; ex::Any; end
const stmts = Stmt[]; const files = String[]
function included(ex, file)
    Meta.isexpr(ex, :call) && (ex.args[1] === :include || ex.args[1] == :(Base.include)) && ex.args[end] isa String || return nothing
    # Beside the including file, or else in `base/`, where most of Base's includes are resolved
    p = normpath(joinpath(dirname(file), ex.args[end])); isfile(p) && return p
    p2 = normpath(joinpath(SRC, ex.args[end])); isfile(p2) ? p2 : p
end
function walk(file, mod)
    (isfile(file) && !(file in files)) || return
    push!(files, file)
    line = Ref(0)
    function go(ex, mod)
        ex isa LineNumberNode && (line[] = ex.line; return)
        inc = included(ex, file)
        inc === nothing || (l = line[]; walk(inc, mod); line[] = l; return)
        Meta.isexpr(ex, :toplevel) && return foreach(a -> go(a, mod), ex.args)
        Meta.isexpr(ex, :module) && return foreach(a -> go(a, [mod; ex.args[2]]), ex.args[3].args)
        # A documented module is `@doc "…" module M … end`: its body is statements too.
        if Meta.isexpr(ex, :macrocall) && Meta.isexpr(ex.args[end], :module)
            return go(ex.args[end], mod)
        end
        push!(stmts, Stmt(relpath(file, SRC), line[], mod, ex))
        # `include` inside another statement (an `if`, a `let`)
        function nested(a, mod)
            i = included(a, file); i === nothing || return walk(i, mod)
            a isa Expr || return
            # `Core.eval(Filesystem, :(include("path.jl")))`: Base.jl fills that module in stages
            into = Meta.isexpr(a, :call, 3) && a.args[1] == :(Core.eval) && a.args[2] isa Symbol && a.args[3] isa Expr
            foreach(b -> nested(b, into ? [mod; a.args[2]] : mod), a.args)
        end
        nested(ex, mod)
    end
    # `mod=Base` gives edition 1.14. Without it `parseall` reads 1.13's syntax, and a file with newer syntax
    # ends early in an `:error` expression that is easy to miss: 40 files did so in this script's first version.
    go(Meta.parseall(read(file, String); filename=file, mod=Base), mod)
end
walk(joinpath(SRC, "boot.jl"), [:Core])
walk(joinpath(SRC, "Base_compiler.jl"), Symbol[])
walk(joinpath(SRC, "Base.jl"), Symbol[])
lines(fs) = sum(countlines, fs)
bad(ex) = Meta.isexpr(ex, (:error, :incomplete)) || (ex isa Expr && any(bad, ex.args))
unparsed() = [string(s.file, ":", s.line) for s in stmts if bad(s.ex)]
println(length(files), " files, ", lines(files), " lines, ", length(stmts), " statements")
# Included by a computed path (Base_compiler.jl:408, Base.jl:330,333)
let nf = length(files), ns = length(stmts)
    # Compiler.jl's module stands inside an `if`, so its path is given here
    for (f, mod) in (("Compiler/src/Compiler.jl", [:Compiler]), ("JuliaSyntax/src/JuliaSyntax.jl", Symbol[]),
                     ("JuliaLowering/src/JuliaLowering.jl", Symbol[]))
        walk(normpath(joinpath(SRC, "..", f)), mod)
    end
    println("and by a computed path, ", length(files) - nf, " files, ", lines(files[nf+1:end]), " lines, ", length(stmts) - ns, " statements")
end
isempty(unparsed()) || error("not parsed: ", join(unparsed(), " "))
println("statements that did not parse: 0")

# --- 1. By reading ------------------------------------------------------------------------------------
# Calls `f` on every node that runs when the code runs: not inside a quote, but inside its `$`.
function running(f, ex, depth=0)
    ex isa QuoteNode && return
    ex isa Expr || return
    if ex.head === :quote; return foreach(a -> running(f, a, depth + 1), ex.args)
    elseif ex.head === :$ && depth > 0; return foreach(a -> running(f, a, depth - 1), ex.args)
    end
    depth == 0 && f(ex)
    foreach(a -> running(f, a, depth), ex.args)
end
callee(ex) = ex isa Symbol ? ex : ex isa GlobalRef ? ex.name :
    Meta.isexpr(ex, :., 2) && ex.args[2] isa QuoteNode ? ex.args[2].value :
    Meta.isexpr(ex, :curly) ? callee(ex.args[1]) : nothing
const DEFINES = Set([:eval, :evalfile, :include, :include_string, :declare_const, :declare_global,
    :setglobal!, :_setsuper!, :delete_method, :delete_binding, Symbol("@eval")])
function direct(body)
    out = Set{Symbol}()
    running(body) do ex
        h = ex.head
        h === :call && callee(ex.args[1]) in DEFINES && push!(out, callee(ex.args[1]))
        h === :macrocall && callee(ex.args[1]) in DEFINES && push!(out, callee(ex.args[1]))
        h === :global && push!(out, :global)
        h === :call && ex.args[1] === :ccall && occursin("eval", string(ex.args[2])) && push!(out, :ccall_eval)
    end
    out
end
function calls(body)
    out = Set{Symbol}()
    running(body) do ex
        ex.head === :call && (c = callee(ex.args[1])) isa Symbol && push!(out, c)
    end
    out
end
sig(ex) = Meta.isexpr(ex, (:where, :(::))) ? sig(ex.args[1]) : ex
const macros = Tuple{Symbol,Stmt,Any}[]; const funs = Dict{Symbol,Vector{Any}}()
function defs(s, ex)
    ex isa Expr || return
    if ex.head === :macro && length(ex.args) == 2
        push!(macros, (Symbol("@", callee(sig(ex.args[1]).args[1])), s, ex))
    elseif ex.head in (:function, :(=)) && length(ex.args) == 2 && Meta.isexpr(sig(ex.args[1]), :call)
        n = callee(sig(ex.args[1]).args[1])
        n isa Symbol && push!(get!(Vector{Any}, funs, n), ex.args[2])
    end
    foreach(a -> defs(s, a), ex.args)
end
foreach(s -> defs(s, s.ex), stmts)
println("\n1. ", length(macros), " macro definitions, ", length(unique(first.(macros))), " names")
println("   whose body evaluates or defines directly:")
for (n, s, ex) in macros
    d = direct(ex.args[2]); isempty(d) || println("   ", n, "  ", s.file, ":", s.line, "  ", join(d, " "))
end
# Helpers are followed by name. A name with more than three methods in the closure (`in`, `==`, `get`) is
# taken as an ordinary function and not followed; part 2 is the check on that.
println("   through helper functions, by the helper that evaluates or defines, with one chain each:")
const reach = Dict{Symbol,Vector{Tuple{Symbol,String}}}()
for (n, s, ex) in macros
    seen = Dict{Symbol,Symbol}(c => :body for c in calls(ex.args[2])); todo = collect(keys(seen)); hits = Symbol[]
    while !isempty(todo)
        c = popfirst!(todo); bodies = get(funs, c, [])
        length(bodies) <= 3 || continue
        any(b -> !isempty(direct(b)), bodies) && push!(hits, c)
        for b in bodies, c2 in calls(b); haskey(seen, c2) || (seen[c2] = c; push!(todo, c2)); end
    end
    for hit in hits
        chain = [hit]; while seen[chain[1]] !== :body; pushfirst!(chain, seen[chain[1]]); end
        push!(get!(Vector{Tuple{Symbol,String}}, reach, hit), (n, join(chain, " > ")))
    end
end
for (hit, ms) in sort!(collect(reach); by=x -> (-length(x[2]), x[1]))
    n, chain = argmin(x -> length(x[2]), ms)
    println("   ", hit, ": ", length(ms), " macros, such as ", n, "  ", chain)
end

# --- 2. By running ------------------------------------------------------------------------------------
Base.JuliaLowering.activate!(false)     # Base's own lowerer while it is built
function module_of(path)
    m = path == [:Core] ? Core : Base
    for n in (path == [:Core] ? Symbol[] : path)
        n === :Base && continue
        (invokelatest(isdefined, m, n) && invokelatest(getglobal, m, n) isa Module) || return nothing
        m = invokelatest(getglobal, m, n)
    end
    m
end
# Every macro call in a statement, those inside quotes and `@eval` too
function macrocalls!(out, ex)
    ex isa Expr || return out
    ex.head === :macrocall && push!(out, ex)
    foreach(a -> macrocalls!(out, a), ex.args); out
end
unquoted(ex) = (c = Ref(0); running(e -> e.head === :macrocall && (c[] += 1), ex); c[])
const tally = Dict{Symbol,Vector{Int}}()     # name => [calls, expanded, moved the world]
const moved = Tuple{Symbol,Stmt}[]; const failed = Dict{Symbol,String}(); const where = Dict{Symbol,Vector{String}}()
const nomod = Set{Vector{Symbol}}()
moves = Set{Symbol}()
for s in stmts
    m = module_of(s.mod); m === nothing && (push!(nomod, s.mod); continue)
    for c in macrocalls!(Expr[], s.ex)
        n = Symbol(replace(string(c.args[1]), r"^(Core|Base|Main)\." => "", "(" => "", ")" => ""))
        t = get!(() -> [0, 0, 0], tally, n); t[1] += 1
        w = Base.get_world_counter()
        try
            invokelatest(macroexpand, m, c; recursive=true); t[2] += 1
        catch e
            get!(failed, n, replace(first(split(sprint(showerror, e), '\n')), r" around .*" => ""))
            push!(get!(Vector{String}, where, n), string(s.file, ":", s.line))
        end
        if Base.get_world_counter() != w
            t[3] += 1; push!(moved, (n, s)); push!(moves, n)
        end
    end
end
# A macro may set its module up on its first use there, which the image has already done for Base's own. So
# also expand each macro's first call, one level deep, in a module that has never seen a macro.
fresh = Symbol[]; tried = Set{Symbol}()
for s in stmts, c in macrocalls!(Expr[], s.ex)
    m = module_of(s.mod); n = callee(c.args[1])
    (m === nothing || !(n isa Symbol) || n in tried) && continue
    f = try Core.eval(m, c.args[1]) catch; continue end
    new = Module(:Fresh); Core.set_edition(new, Base.LATEST_EDITION); w = Base.get_world_counter()
    try invokelatest(macroexpand, new, Expr(:macrocall, f, c.args[2:end]...); recursive=false); push!(tried, n) catch; end
    Base.get_world_counter() == w || push!(fresh, n)
end
println("\n2. ", sum(t[1] for t in values(tally)), " macro calls of ", length(tally), " names; expanded ",
        sum(t[2] for t in values(tally)), "; moved the world counter: ", length(moved))
println("   first use in a fresh module: ", length(tried), " macros tried; moved the world: ", isempty(fresh) ? "none" : join(fresh, " "))
for (n, s) in moved; println("   moved: ", n, "  ", s.file, ":", s.line); end
isempty(nomod) || println("   modules not in the image: ", collect(nomod))
# The check itself: `@main` defines a global while it expands, so it must move the counter
let w = Base.get_world_counter()
    invokelatest(macroexpand, Module(:Control), Expr(:macrocall, var"@main", LineNumberNode(1)))
    println("   control, `@main` moves the world: ", Base.get_world_counter() > w)
end
println("   not expanded:")
for (n, t) in sort!(collect(tally); by=x -> (x[2][2] - x[2][1], string(x[1]))); t[1] == t[2] && continue
    println("   ", n, "  ", t[1] - t[2], " of ", t[1], "  ", get(failed, n, "")[1:min(end, 90)], "  ", join(first(where[n], 3), " "))
end

# --- 3. Statements that could tell -------------------------------------------------------------------
many = [s for s in stmts if unquoted(s.ex) >= 2]
println("\n3. statements with two or more macro calls outside quotes: ", length(many), "; of these, with a call that moves the world: ",
        count(s -> any(((n, t),) -> t === s, moved), many))
# A macro defined and used in one statement, which no lowerer allows
same = [(s, n) for s in stmts for (n, t, ex) in macros if t === s && !Meta.isexpr(s.ex, :macro) &&
        any(c -> callee(c.args[1]) === n, macrocalls!(Expr[], s.ex))]
println("   statements that define a macro and use it: ", length(same))
for (s, n) in same; println("   ", n, "  ", s.file, ":", s.line); end
