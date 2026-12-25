# Writes what one call runs in Julia 1.14.0-rc1 as an `Image` on the shapes of src/State.antt, for a checker to run.
#
#     JULIA="julia -O1 --startup-file=no"      # 1.14.0-rc1, and no other version
#     $JULIA tools/export.jl tools/programs/sum.jl    'f(10)' SumImage
#     $JULIA tools/export.jl tools/programs/push.jl   'p(40)' PushImage
#     $JULIA tools/export.jl tools/programs/length.jl 'l()'   LengthImage
#
# The toy kernel (docs/frontier/boot-julia) runs the call, and tells which methods ran and by which choices. All else is asked of rc1 itself.
# The toy is looked for on this branch, then in a worktree of its own beside this one. TOY names its file otherwise.
# tools/readback.jl reads an image back, and compares it with rc1.
module Export

const HERE = @__DIR__
const TOY = let top = normpath(HERE, "../../../../.."), file = "docs/frontier/boot-julia/BootKernel/src/BootKernel.jl"
    places = [get(ENV, "TOY", ""), joinpath(top, file), normpath(top, "../boot-julia", file)]
    i = findfirst(isfile, places)
    i === nothing ? error("no toy kernel: set TOY to its BootKernel.jl") : places[i]
end
VERSION == v"1.14.0-rc1" || error("this is for Julia 1.14.0-rc1")
include(TOY)
const K = BootKernel

"What the shapes have no place for. A binding with such a value is left out; anywhere else it ends the export."
struct NoPlace <: Exception
    what::String
end
Base.showerror(io::IO, e::NoPlace) = print(io, "the shapes have no place for ", e.what)
no_place(what...) = throw(NoPlace(string(what...)))

# ---- Terms

"A constructor and its arguments: terms, lists of them, numbers, or texts that are written as they stand."
struct App
    head::String
    args::Vector{Any}
end
app(head, args...) = App(head, Any[args...])

"A term with a name. It's written once, under that name, if `always` or if it occurs twice. Else it's written out where it stands."
mutable struct Named
    name::String
    type::String
    term::Any
    always::Bool
    note::String
    times::Int
end
Named(name, type, term, always, note = "") = Named(name, type, term, always, note, 0)

# The file is written twice: the first time only to count, and to put what others mention before them.
const COUNTING = Ref(true)
const NAMED = Named[]
stands(x::Named) = x.always || x.times > 1

whole(x::Union{Integer,String}) = string(x)
whole(x::App) = join([x.head; map(part, x.args)], " ")
whole(x::Vector) = isempty(x) ? "[]" : string("[ ", join(map(whole, x), ", "), " ]")
function whole(x::Named)
    COUNTING[] || return stands(x) ? x.name : whole(x.term)
    x.times += 1
    x.times == 1 && (whole(x.term); push!(NAMED, x))
    x.name
end
part(x) = whole(x)
part(x::App) = isempty(x.args) ? x.head : string("(", whole(x), ")")
part(x::Named) = COUNTING[] || stands(x) ? whole(x) : part(x.term)

# ---- Names. In AnTT a name is any run of characters but spaces and ( ) { } . ; , @ " « »

"The constructors of a type that is declared in src/FILE.antt."
function constructors(file, type)
    lines = readlines(joinpath(HERE, "..", "src", file * ".antt"))
    first = findfirst(l -> occursin(Regex("^ *pub data $type "), l), lines)
    first === nothing && error("src/", file, ".antt declares no ", type)
    margin = length(match(r"^ *", lines[first]).match) + 2
    own = Iterators.takewhile(l -> startswith(l, " "^margin), lines[first+1:end])
    [String(m[1]) for m in (match(r"^ *(\S+) : ", l) for l in own) if m !== nothing]
end
const BUILTINS = constructors("Names", "Builtin")
const FOREIGN = constructors("Names", "Foreign")

const MODULE_OF = Dict{String,String}()     # each name that an image may bring in, and where it's from
for (from, names) in [
        "julia.State" => ["Cell"; "Text"; "Ty"; "Val"; "Var"; [constructors("State", T) for T in
            ("Ref", "Ty", "Var", "Val", "Place", "Vals", "Arg", "Rhs", "Stmt", "Kind", "Meaning", "Event", "Held")]...],
        "julia.Names" => ["Builtin", "Foreign"], "std.Option" => ["none", "some"], "std.Bool" => ["false", "true"]]
    foreach(n -> MODULE_OF[n] = from, names)
end
const OURS = split("S List ℕ image callee arguments objects declarations modules events choices a_function a_builtin")
const RESERVED = split("data record deriving module where use mod pub package open as unfoldable abbrev axiom unfold unfolding ruleset mutual infix infixl
    infixr elim let in do λ Type 𝕀 𝔽 coe fcoe tcoe hcom com")
const TAKEN = Set{String}([collect(keys(MODULE_OF)); OURS; RESERVED])

function free_name(wanted)
    occursin(r"^(--|\?)", wanted) && (wanted = "_" * wanted)        # it would begin a comment, or be a hole
    name, n = wanted, 1
    while name in TAKEN
        name = string(wanted, "~", n += 1)
    end
    push!(TAKEN, name)
    name
end
const SPELLED = Dict('{' => '⟨', '}' => '⟩', '(' => '⟨', ')' => '⟩', '.' => '·', ',' => '‚', ';' => '⁏', '@' => '＠', '"' => '″',
    '«' => '‹', '»' => '›', '⦃' => '⟪', '⦄' => '⟫', '◌' => '○', ' ' => '_')
spelled(s) = join(isprint(c) ? get(SPELLED, c, c) : '␦' for c in s)
plainly(x) = replace(string(x), "Core." => "", "Base." => "", '\n' => ' ')     # for comments, and to make names from

const TEXTS = Dict{String,Named}()
text(s) = get!(TEXTS, String(s)) do
    Named(free_name(string("'", spelled(String(s)), "'")), "Text", Any[Int(b) for b in codeunits(String(s))], true)
end

# ---- What has a number: declarations, modules, and names of objects (`start 0` is the main task)

const DECLARED = Core.TypeName[]
const NUMBER = IdDict{Core.TypeName,Int}()
number(tn::Core.TypeName) = get!(() -> (push!(DECLARED, tn); length(DECLARED) - 1), NUMBER, tn)

const MODULES = Module[Core, Base, Main]
function home(m::Module)
    n = findfirst(==(m), MODULES)
    n === nothing || return n - 1
    push!(MODULES, m)
    n = length(MODULES) - 1
    home(parentmodule(m))
    n
end

const STARTS = Ref(0)
next_start() = STARTS[] += 1

struct Object
    start::Int
    at::Int
    type::Any
    cells::Vector{Any}
    note::String
end
const OBJECTS = Object[]
const ROOM = Ref(4294967296)        # the next address
function object(T, bytes, note)
    push!(OBJECTS, Object(next_start(), ROOM[], ty(T), Any[], note))
    ROOM[] += 16 + cld(bytes, 16) * 16      # a header of 16 bytes stands before each
    OBJECTS[end]
end

# ---- Types

const VARS = IdDict{TypeVar,Named}()
function tyvar(v::TypeVar)
    haskey(VARS, v) && return VARS[v]
    n = next_start()
    VARS[v] = Named(free_name(string(spelled(String(v.name)), "#", n)), "Var", app("tvar", app("start", n), text(v.name), ty(v.lb), ty(v.ub)), true)
end

"The variables that no `where` in `x` binds."
function open_vars(@nospecialize(x), bound = (), found = TypeVar[])
    if x isa TypeVar
        x in bound || x in found || push!(found, x)
    elseif x isa UnionAll
        foreach(y -> open_vars(y, bound, found), (x.var.lb, x.var.ub))
        open_vars(x.body, (bound..., x.var), found)
    elseif x isa DataType
        foreach(y -> open_vars(y, bound, found), x.parameters)
    elseif x isa Union{Union,Core.TypeEq,Core.TypeEgal,Core.TypeofVararg}
        foreach(i -> isdefined(x, i) && open_vars(getfield(x, i), bound, found), 1:nfields(x))
    end
    found
end

# What `Base` itself calls a long union: `BitInteger`, say
const UNIONS = IdDict{Any,String}()
for name in sort!(names(Base; all = true); by = n -> (length(String(n)), n), rev = true)
    isdefinedglobal(Base, name) && isconst(Base, name) || continue
    T = getglobal(Base, name)
    T isa Union && (UNIONS[T] = String(name))
end

const PARAMETRIC = IdDict{Core.TypeName,Named}()
const TYPES = IdDict{Any,Named}()
function ty(@nospecialize(T))
    T === Union{} && return app("bottom")
    T isa TypeVar && return app("var", tyvar(T))
    haskey(TYPES, T) && return TYPES[T]
    simple = T isa DataType && isempty(T.parameters) && T !== Tuple{}
    term = if simple
        app("named", number(T.name), app("empty"))
    elseif T isa DataType
        n = number(T.name)
        name = get!(() -> Named(free_name(string(spelled(String(T.name.name)), "′")), "ℕ", n, true), PARAMETRIC, T.name)
        app("named", name, vals(T.parameters))
    elseif T isa Union
        app("union", ty(T.a), ty(T.b))
    elseif T isa UnionAll
        app("every", tyvar(T.var), ty(T.body))
    elseif T isa Core.TypeEq
        app("type", val(T.T))
    elseif T isa Core.TypeEgal
        app("only", val(T.T))
    elseif T isa Core.TypeofVararg
        # `Vararg` by itself waits for its parameters. In a tuple type it doesn't occur: rc1 makes `Vararg{Any}` of it
        isdefined(T, :T) || no_place("a bare Vararg")
        isdefined(T, :N) ? app("varargs", ty(T.T), val(T.N)) : app("vararg", ty(T.T))
    else
        no_place("the type ", T)
    end
    said = T === Type ? "Type{_}" : plainly(T)
    marks = [string("#", tyvar(v).term.args[1].args[1]) for v in open_vars(T)]
    name, whole_name = map(s -> string(spelled(replace(s, ", " => ",")), marks...), (said, string(T)))
    name in TAKEN && (name = whole_name)
    short = haskey(UNIONS, T) ? UNIONS[T] : length(name) > 60 ? string(first(name, 50), "…") : name
    TYPES[T] = Named(free_name(short), "Ty", term, simple, short == name ? "" : said)
end

# ---- Values

vals(xs) = foldr((x, rest) -> app("more", val(x), rest), collect(Any, xs); init = app("empty"))
fields(@nospecialize(x)) =
    foldr((i, rest) -> isdefined(x, i) ? app("more", val(getfield(x, i)), rest) : app("gap", rest), 1:nfields(x); init = app("empty"))

const BYTES = Dict{UInt8,Named}()
byte(b) = get!(() -> Named(free_name(string("byte", Int(b))), "Cell", app("some", app("bits", ty(UInt8), Int(b))), true), BYTES, b)

const HELD = Dict{Ptr{Cvoid},Tuple{Object,Any}}()       # by where they lie in this process, and kept, so that they stay there

"The object for a String, a Memory, or another mutable thing. Each is made once. Two equal texts are two objects, if they are two in rc1."
function held(@nospecialize(x))
    at = ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), x)
    haskey(HELD, at) && return HELD[at][1]
    T = typeof(x)
    o = object(T, x isa String ? sizeof(x) + 1 : x isa GenericMemory ? sizeof(x) : sizeof(T), x isa String ? repr(x) : summary(x))
    HELD[at] = (o, x)       # before its cells, which may lead back to it
    cell(there, i, f) = push!(o.cells, there(x, i) ? app("some", val(f(x, i))) : app("none"))
    if x isa String
        append!(o.cells, map(byte, codeunits(x)), [byte(0x00)])
    elseif x isa GenericMemory
        foreach(i -> cell(isassigned, i, getindex), eachindex(x))
    else
        foreach(i -> cell(isdefined, i, getfield), 1:nfields(x))
    end
    o
end

const UNSIGNED = Dict(1 => UInt8, 2 => UInt16, 4 => UInt32, 8 => UInt64, 16 => UInt128)

function val(@nospecialize(x))
    x isa Union{Type,TypeVar,Core.TypeofVararg} && return app("typ", ty(x))
    x isa Symbol && return app("sym", text(x))
    x isa Module && return app("def", ty(Module), home(x))
    x isa Core.TypeName && return app("def", ty(Core.TypeName), number(x))
    T = typeof(x)
    x isa GenericMemoryRef && return app("item", ty(T), app("start", held(x.mem).start), Core.memoryrefoffset(x) - 1)
    if x isa Ptr
        x == C_NULL || no_place("a pointer into this process")
        return app("ptr", ty(T), app("nowhere"), 0)
    end
    isprimitivetype(T) && return app("bits", ty(T), reinterpret(UNSIGNED[sizeof(T)], x))
    x isa Core.SimpleVector && return app("struct", ty(T), vals(x))
    if ismutabletype(T)
        writable(x) || no_place("an object of type ", T)
        return app("ref", ty(T), app("start", held(x).start))
    end
    app("struct", ty(T), fields(x))
end

"""
Is there a place for this value? It has to be asked first, since `val` makes objects and declarations on its way. There's none for a pointer into
this process, for the runtime's own objects (a method, a task, a binding), and for what leads to over 10,000 objects or to a large one.
"""
function writable(@nospecialize(x), seen = Base.IdSet{Any}())
    x isa Core.TypeofVararg && return isdefined(x, :T)
    x isa Union{Type,TypeVar,Symbol,Module,Core.TypeName,String} && return true
    x isa Ptr && return x == C_NULL
    x isa Core.SimpleVector && return all(y -> writable(y, seen), x)
    T = typeof(x)
    isprimitivetype(T) && return haskey(UNSIGNED, sizeof(T))
    x isa GenericMemoryRef && return writable(x.mem, seen)
    if ismutabletype(T)
        x in seen && return true
        length(push!(seen, x)) > 10_000 && return false
        x isa GenericMemory && return length(x) <= 10_000 && all(i -> !isassigned(x, i) || writable(x[i], seen), eachindex(x))
        T.name.module === Core && !(x isa Union{Array,Expr,Core.Box}) && return false
    end
    all(i -> !isdefined(x, i) || writable(getfield(x, i), seen), 1:nfields(x))
end

# ---- Declarations

function builtin_name(f::Core.Builtin)
    s = String(nameof(f))
    s = s == "===" ? "egal" : s == "<:" ? "subtype" : replace(s, r"!$" => "")
    s in BUILTINS || no_place("the builtin ", s)
    "Builtin." * s
end

const KNOWN = readlines(joinpath(HERE, "known.txt"))
# Their fields are the runtime's own business. One whose type mentions a declaration outside of known.txt is written `Any`.
const RUNTIMES_OWN = [DataType, Core.TypeName, Method, Core.CodeInfo, Task, Module, Core.Binding, Core.BindingPartition, Core.MethodInstance]

function all_known(@nospecialize(T))
    T isa DataType && return get(NUMBER, T.name, length(KNOWN)) < length(KNOWN) && all(all_known, T.parameters)
    T isa Union ? all_known(T.a) && all_known(T.b) : T isa UnionAll ? all_known(T.body) : true
end

struct Declaration
    term::Any       # its text, if it's a function's type; else its fields
    note::String
end

function declare(tn::Core.TypeName)
    d = Base.unwrap_unionall(tn.wrapper)::DataType
    said = plainly(tn.wrapper)
    if d <: Function && isdefined(d, :instance) && isempty(d.parameters) && (d.super === Function || d.super === Core.Builtin)
        f = d.instance
        return Declaration(f isa Core.Builtin ? app("a_builtin", text(tn.name), home(tn.module), builtin_name(f)) :
            app("a_function", text(tn.name), home(tn.module)), said)
    end
    n = length(tn.names)
    given = n - tn.n_uninitialized
    numbers(ok) = Any[i - 1 for i in 1:n if ok(d, i)]
    types, hidden = collect(Any, d.types)[1:n], Symbol[]
    if d in RUNTIMES_OWN
        for i in 1:n
            all_known(types[i]) || (types[i] = Any; push!(hidden, tn.names[i]))
        end
    end
    # the third flag is C's `mayinlinealloc`: unset for a struct that contains itself, and for a few of the runtime's own, such as Union
    kind = isabstracttype(d) ? app("abstract") : isprimitivetype(d) ? app("primitive", Core.bitsizeof(d)) :
        app(ismutabletype(d) ? "mutable" : tn.flags & 0x04 == 0 ? "boxed" : "plain", given)
    Declaration([
        "name" => text(tn.name), "home" => home(tn.module),
        "params" => d === Tuple ? Any[] : Any[tyvar(v) for v in d.parameters], "super" => app("some", ty(d.super)),
        "fields" => Any[text(x) for x in tn.names], "types" => Any[ty(T) for T in types],
        "consts" => ismutabletype(d) ? numbers(isconst) : Any[], "atomics" => numbers(Base.isfieldatomic), "kind" => kind, "builtin" => "none",
    ], isempty(hidden) ? said : string(said, "; `Any` stands for the type of ", join(hidden, ", ")))
end

# ---- Code

"A C function or a C global, as a pointer. Its library isn't written: rc1's names are enough to tell them apart."
function c_pointer(@nospecialize(x))
    x isa Expr && x.head === :tuple && (x = x.args[1])
    x isa QuoteNode && (x = x.value)
    x isa Union{Symbol,String} || return arg(x)
    name = replace(String(x), '.' => '_')
    app("lit", app("ptr", ty(Ptr{Nothing}), app("entry", name in FOREIGN ? "Foreign." * name : app("Foreign.other", text(String(x)))), 0))
end

function arg(@nospecialize(x))
    x isa Core.SlotNumber && return app("slot", x.id)
    x isa Core.SSAValue && return app("ssa", x.id)
    x isa GlobalRef && return app("global", home(x.mod), text(x.name))
    x isa QuoteNode && return app("lit", val(x.value))
    x isa Expr && x.head === :static_parameter && return app("static", x.args[1])
    x isa Union{Expr,Core.Argument} && no_place("the operand ", x)
    app("lit", val(x))
end
args(xs) = Any[arg(x) for x in xs]

function rhs(@nospecialize(x))
    x isa Expr || return app("arg", arg(x))
    h, a = x.head, x.args
    h === :call && return app("call", args(a))
    h === :new && return app("new", args(a))
    h === :splatnew && return app("splatnew", args(a)...)
    if h === :foreigncall
        types = a[3]::Core.SimpleVector
        return app("ccall", c_pointer(a[1]), ty(a[2]), Any[ty(T) for T in types], args(a[6:5+length(types)]))
    end
    h === :foreignglobal && return app("arg", c_pointer(a[1]))
    h === :cfunction && return app("cfunction", args(a))
    h === :isdefined && length(a) == 1 && return app("isdefined", arg(a[1]))
    h === :the_exception && return app("the_exception")
    h === :copyast && return app("copyast", arg(a[1]))
    h === :boundscheck && return app("boundscheck")
    h === :gc_preserve_begin && return app("preserve", args(a))
    h === :static_parameter && return app("arg", arg(x))
    no_place("the expression ", x)
end

const NO_MEANING = (:meta, :inbounds, :loopinfo, :gc_preserve_end, :aliasscope, :popaliasscope)

function stmt(@nospecialize(s), used::Bool)
    s === nothing && return used ? app("eval", app("arg", arg(s))) : app("skip")
    s isa Core.GotoNode && return app("goto", s.label)
    s isa Core.GotoIfNot && return app("gotoifnot", arg(s.cond), s.dest)
    s isa Core.EnterNode && return app("enter", s.catch_dest, isdefined(s, :scope) ? app("some", arg(s.scope)) : app("none"))
    s isa Core.NewvarNode && return app("newvar", s.slot.id)
    if s isa Core.ReturnNode
        isdefined(s, :val) || no_place("a statement that can't be reached")
        return app("return", arg(s.val))
    elseif s isa Expr
        s.head === :(=) && return app("assign", (s.args[1]::Core.SlotNumber).id, rhs(s.args[2]))
        s.head === :leave && return app("leave", count(!isnothing, s.args))
        s.head === :pop_exception && return app("pop_exception", (s.args[1]::Core.SSAValue).id)
        s.head === :latestworld && return app("latestworld")
        s.head in NO_MEANING && return app("skip")
    end
    app("eval", rhs(s))
end

"Every operand of a statement, wherever it stands in it."
function operands(f, @nospecialize(x))
    x isa Expr ? foreach(y -> operands(f, y), x.args) :
        x isa Core.ReturnNode ? isdefined(x, :val) && operands(f, x.val) :
        x isa Core.GotoIfNot ? operands(f, x.cond) :
        x isa Core.EnterNode ? isdefined(x, :scope) && operands(f, x.scope) : f(x)
    nothing
end

struct Ran
    method::Method
    name::String
    sig::Any
    statics::Vector{Any}
    code::Vector{Any}
    slots::Vector{Any}
    lines::Vector{Any}
    file::Any
    object::Int
end

function ran(m::Method, info::Core.CodeInfo)
    isdefined(m, :generator) && no_place("the code that a generator made for ", m)
    vars, sig = Any[], m.sig
    while sig isa UnionAll
        push!(vars, tyvar(sig.var))
        sig = sig.body
    end
    used = Set{Int}()
    foreach(s -> operands(x -> x isa Core.SSAValue && push!(used, x.id), s), info.code)
    code = Any[stmt(s, i in used) for (i, s) in enumerate(info.code)]
    # The line that a stack trace shows for a statement: 0 where rc1 knows none
    lines = Any[max(0, Int(ccall(:jl_cdi_firstxy, NTuple{2,Int32}, (Any, Int32), info.debuginfo, i)[1])) for i in eachindex(info.code)]
    file = replace(String(m.file), dirname(Sys.BINDIR) * "/" => "")
    Ran(m, free_name(string(spelled(String(m.name)), "‹", spelled(basename(file)), ":", m.line, "›")), ty(m.sig), vars, code,
        Any[text(x) for x in info.slotnames], lines, text(file), object(Method, 0, string("the method ", m.name, ", ", file, ":", m.line)).start)
end

# ---- The run on the toy

const CODES = K.Code[]                      # the methods' codes, in the order in which they first ran
const ASKED = Tuple{Module,Symbol}[]        # names that a builtin was asked for: `Core.sizeof` in Julia is `getproperty(Core, :sizeof)`
const READ = Set{Tuple{Module,Symbol}}()    # names that a statement mentioned when it ran
const SEEN = IdDict{Any,Nothing}()          # the types of all values, and all types that were values

function look(st)
    fr = st.frames[end]
    any(c -> c.info === fr.code.info, CODES) || push!(CODES, fr.code)
    s = fr.code.info.code[fr.pc]
    operands(x -> x isa GlobalRef && push!(READ, (x.mod, x.name)), s)
    s isa Expr && s.head === :(=) && (s = s.args[2])
    s isa Expr && s.head === :call && length(s.args) > 2 || return
    f, m, name = try
        map(x -> K.value(fr, x), s.args[1:3])
    catch
        return      # the step will throw it
    end
    f isa Core.Builtin && m isa Module && name isa Symbol && !((m, name) in ASKED) && push!(ASKED, (m, name))
    nothing
end

function saw(@nospecialize(v))
    SEEN[typeof(v)] = nothing
    v isa Type && (SEEN[v] = nothing)
    nothing
end

"Runs the call. Gives the number of steps, whether it threw, and what it answered or threw."
function run(@nospecialize(f), arguments)
    w = Base.get_world_counter()
    st = K.start(K.frame(K.code_for(f, arguments, w), f, arguments, w))
    while !st.done
        look(st)
        K.step!(st)
        st.done && break
        fr = st.frames[end]
        1 < fr.pc && fr.ssa[fr.pc-1] !== K.UNSET && saw(fr.ssa[fr.pc-1])
    end
    st.steps, st.threw, st.value
end

function natively(@nospecialize(f), arguments)
    try
        false, Base.invokelatest(f, arguments...)
    catch e
        true, e
    end
end

# ---- What goes into an image

function gather(@nospecialize(f), given, @nospecialize(answer))
    for (i, line) in enumerate(KNOWN)
        number(Base.unwrap_unionall(Core.eval(Main, Meta.parse(line))).name) == i - 1 || error("known.txt names one type twice: ", line)
    end
    callee, arguments = val(f), Any[val(a) for a in given]

    # A call by `invoke` makes no choice, and isn't in the toy's table
    asked = IdDict{Any,Any}(c.info => tt for (tt, c) in only(values(K.CODES)))
    choices = [(Any[ty(T) for T in asked[c.info].parameters], c.method, Any[val(p) for p in c.sparams]) for c in CODES if haskey(asked, c.info)]

    methods, wanted = Ran[], Set{Tuple{Module,Symbol}}()
    for m in unique(c.method for c in CODES)
        info = Base.uncompressed_ir(m)
        push!(methods, ran(m, info))
        foreach(s -> operands(x -> x isa GlobalRef && push!(wanted, (x.mod, x.name)), s), info.code)
    end

    meanings, left_out = Tuple{App,String}[], String[]
    for (m, n) in sort!(collect(union(wanted, ASKED)); by = p -> (home(p[1]), String(p[2])))
        said = string(plainly(m), ".", n)
        if !isdefinedglobal(m, n)
            push!(left_out, said * " means nothing")
        elseif !writable(getglobal(m, n))
            needed = (m, n) in READ || (m, n) in ASKED
            push!(left_out, string(said, " is ", summary(getglobal(m, n)), needed ? ", and the run needs it" : ""))
        else
            (m, n) in wanted || (said *= ", which only a builtin asks for")
            push!(meanings, (app("means", home(m), text(n), meaning(m, n)), said))
        end
    end
    result = isbits(answer) ? val(answer) : nothing      # what else it may be would put objects into the image

    # Every type that turned up in the run, and then all that the declarations themselves mention
    foreach(ty, sort!(collect(keys(SEEN)); by = string))
    declarations = Declaration[]
    while length(declarations) < length(DECLARED)
        push!(declarations, declare(DECLARED[length(declarations)+1]))
    end
    (; callee, arguments, choices, methods, meanings, left_out, result, declarations)
end

function meaning(m::Module, n::Symbol)
    now = app("some", val(getglobal(m, n)))
    isconst(m, n) && return app("constant", now)
    T = Core.get_binding_type(m, n)
    o = object(T, 8, string("the global ", m, ".", n))
    push!(o.cells, now)
    app("variable", app("start", o.start), ty(T))
end

# ---- The file

record(pairs...) = string("record { ", join((string(k, " = ", whole(v)) for (k, v) in pairs), "; "), " }")

"A list, each member on a line of its own with a comment."
function a_list(io, name, type, members)
    println(io, "\nabbrev ", name, " : List ", type)
    isempty(members) && return println(io, name, " = []")
    println(io, name, " = [")
    for (i, (term, note)) in enumerate(members)
        println(io, "  ", term, i < length(members) ? "," : "", "  -- ", note)
    end
    println(io, "]")
end

"Long lists of short things, some to a line."
function filled(xs, indent, width = 130)
    lines, line = String[], indent
    for (i, x) in enumerate(xs)
        x = string(x, i < length(xs) ? "," : "")
        length(line) + length(x) + 1 > width && (push!(lines, rstrip(line)); line = indent)
        line = string(line, line == indent ? "" : " ", x)
    end
    join(push!(lines, line), "\n")
end

function write_method(io, r::Ran)
    m, name = r.method, whole(text(r.method.name))
    println(io, "\n-- ", plainly(m))
    println(io, "abbrev ", r.name, " : S.Method")
    println(io, r.name, " = record {")
    println(io, "  sig = ", whole(r.sig), ";")
    println(io, "  name = ", name, "; home = ", home(m.module), "; generator = none; object = start ", r.object, ";")
    println(io, "  body = some (record {")
    println(io, "    name = ", name, "; home = ", home(m.module), "; file = ", whole(r.file), "; nargs = ", Int(m.nargs), "; isva = ", m.isva, "; statics = ",
        whole(r.statics), ";")
    println(io, "    slots = [\n", filled(map(whole, r.slots), "      "), " ];")
    println(io, "    code = [")
    for (i, s) in enumerate(r.code)
        println(io, "      ", whole(s), i < length(r.code) ? "," : "", "  -- ", i)
    end
    println(io, "    ];")
    println(io, "    lines = [\n", filled(r.lines, "      "), " ] }) }")
end

function write_image(io, g)
    println(io, "\n-- the declaration of a function's type: it has no field, and so one value")
    println(io, "abbrev a_function : Text → ℕ → S.Decl")
    println(io, "a_function name home = record {")
    println(io, "  name = name; home = home; params = []; super = some ", whole(ty(Function)), "; fields = []; types = []; consts = []; atomics = []; ",
        "kind = plain 0; builtin = none }")
    println(io, "\nabbrev a_builtin : Text → ℕ → Builtin → S.Decl")
    println(io, "a_builtin name home b = record (a_function name home) { super = some ", whole(ty(Core.Builtin)), "; builtin = some b }")
    a_list(io, "declarations", "S.Decl",
        [(d.term isa App ? whole(d.term) : record(d.term...), string(i - 1, " ", d.note)) for (i, d) in enumerate(g.declarations)])
    a_list(io, "modules", "(Text × ℕ)",
        [(string("(", whole(text(nameof(m))), ", ", home(parentmodule(m)), ")"), string(i - 1, " ", m)) for (i, m) in enumerate(MODULES)])
    a_list(io, "objects", "(S.Ref × S.Obj)",
        [(string("(start ", o.start, ", record { type = ", whole(o.type), "; at = some ", o.at, "; held = cells ", whole(o.cells), " })"), o.note)
         for o in sort(OBJECTS; by = o -> o.start)])
    foreach(r -> write_method(io, r), g.methods)
    a_list(io, "events", "S.Event", [
        [(whole(t), string(i - 1, " ", note)) for (i, (t, note)) in enumerate(g.meanings)];
        [("adds " * r.name, string(length(g.meanings) + i - 1)) for (i, r) in enumerate(g.methods)]])
    place(m) = length(g.meanings) + findfirst(r -> r.method === m, g.methods) - 1
    a_list(io, "choices", "S.Chosen",
        [(record("key" => key, "method" => place(m), "statics" => statics), string(m.name, ", ", m.file, ":", m.line)) for (key, m, statics) in g.choices])
    println(io, "\nabbrev pub image : S.Image")
    println(io, "image = record { heap = objects; defs = record { types = declarations; modules = modules; events = events }; chosen = choices }")
    println(io, "\nabbrev pub callee : Val\ncallee = ", whole(g.callee))
    println(io, "\nabbrev pub arguments : List Val\narguments = ", whole(g.arguments))
end

"The named terms: texts first, a line each, and then types, their variables and the bytes of Strings."
function write_names(io)
    for texts in (true, false), x in NAMED
        stands(x) && (x.type == "Text") == texts || continue
        println(io, texts ? "" : "\n", "abbrev ", x.name, " : ", x.type, x.note == "" ? "" : "  -- " * x.note, "\n", x.name, " = ", whole(x.term))
    end
end

"What to bring in: every name that stands outside a comment, and isn't one that a `=` defines."
function write_uses(io, written)
    words = Set(split(replace(written, r"(^|\s)--\s.*$"m => "", r"\S+ = " => ""), r"[\s(){};,]+"))
    foreach(T -> any(startswith(T * "."), words) && push!(words, T), ("Builtin", "Foreign"))
    println(io, "from Prim.Native.Nat use ℕ")
    for from in ("std.Bool", "std.List", "std.Option", "julia.Names", "julia.State")
        from == "julia.State" && println(io, "use julia.State as S")
        brought = from == "std.List" ? ["List", "[]", "◌∷◌"] : sort!([n for (n, place) in MODULE_OF if place == from && n in words])
        isempty(brought) && continue
        line = string("from ", from, " use ", join(brought, ", "))
        println(io, length(line) <= 130 ? line : string("from ", from, " use\n", filled(brought, "    ")))
    end
end

"The builtins, intrinsics or C functions that the run called."
loans(kind) = sort!([String(w isa Symbol ? w : nameof(w)) for ((k, w), _) in K.LOANS if k === kind])

function main(program, call, name)
    # a program's own name is all that the image says of where it lies
    Base.include_string(Main, read(program, String), basename(program))
    Base.invokelatest(main, program, call, name, Meta.parse(call))
end

function main(program, call, name, x::Expr)
    x.head === :call || error("not a call: ", call)
    f = Core.eval(Main, x.args[1])
    given() = Any[Core.eval(Main, a) for a in x.args[2:end]]        # made anew each time, since a call may change them
    threw, answer = natively(f, given())
    steps, toy_threw, toy_answer = run(f, given())
    threw == toy_threw && (answer === toy_answer || repr(answer) == repr(toy_answer)) ||
        error("the toy answers ", repr(toy_answer), ", and rc1 ", repr(answer), ", unless a second run differs from the first")
    length(K.CODES) == 1 || no_place("choices in more than one world")

    g = gather(f, given(), answer)
    write_image(devnull, g)
    COUNTING[] = false
    written = sprint(write_names) * sprint(write_image, g)
    counts = string(length(g.methods), " methods with ", sum(r -> length(r.code), g.methods), " statements, ", length(g.choices), " choices, ",
        length(g.declarations), " declarations, ", length(g.meanings), " bindings")
    lent = [what => loans(kind) for (what, kind) in
        ("builtins" => :builtin, "intrinsics" => :intrinsic, "C functions" => :c_function, "C globals" => :c_global) if !isempty(loans(kind))]

    open(joinpath(HERE, "..", "src", name * ".antt"), "w") do io
        println(io, "-- What `", call, "` runs in Julia 1.14.0-rc1, as data: `callee` and `arguments` go in, and `image` is what the run needs.")
        println(io, "-- Written by tools/export.jl from the program ", basename(program), ":")
        foreach(l -> println(io, "--     ", l), eachline(program))
        println(io, "-- rc1 ", threw ? "throws " : "answers ", replace(repr(answer), '\n' => ' '),
            g.result === nothing ? "" : string(", here `", whole(g.result), "`"), ". The toy kernel answers the same, after ", steps, " steps.")
        println(io, "-- In here: ", counts, ".")
        foreach(((what, names),) -> println(io, "-- The run calls these ", what, ":\n", filled(names, "--     ")), lent)
        isempty(g.left_out) || println(io, "-- Left out, since the shapes have no place for it:")
        foreach(l -> println(io, "--     ", l), g.left_out)
        println(io, """
            --
            -- Statements, slots and static parameters count from 1; all else from 0, the numbers of fields too. In a list, the number after `--` is the
            -- line's own. `'push!'` is a text, `Int64` a type, and `Ptr′` the number of a declaration with parameters. `T#7` is the type variable T whose
            -- name is `start 7`, and `Vector#7` is Vector{T} for that T. `push!‹array·jl:9›` is the method that array.jl defines at line 9. In a name, `·`
            -- is a dot, `‚` a comma, and ⟨ ⟩ are braces.""")
        println(io, "-- Modules: ", join((string(i - 1, " ", m) for (i, m) in enumerate(MODULES)), ", "), ".")
        write_uses(io, written)
        println(io)
        print(io, written)
    end
    println(name, ": ", counts, ", ", steps, " steps, answer ", repr(answer))
    foreach(((what, names),) -> println("  ", what, ": ", join(names, " ")), lent)
    println("  left out: ", isempty(g.left_out) ? "nothing" : join(g.left_out, "; "))
end

end

Export.main(ARGS...)
