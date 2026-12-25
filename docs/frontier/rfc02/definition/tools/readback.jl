# Reads an image back as the checker evaluates it, compares all of it with rc1, and runs it.
#
#     JULIA="julia -O1 --startup-file=no --threads=1,0"      # 1.14.0-rc1, and no other version
#     for x in image callee arguments; do ./check.sh nf --whole src/PushImage.antt $x; done | $JULIA tools/readback.jl tools/programs/push.jl
#     for x in image calls throws; do ./check.sh nf --whole src/ProgramsImage.antt $x; done | $JULIA tools/readback.jl PROGRAMS.jl
#
# It shares no code with tools/export.jl, but the toy kernel. It turns each term back into what it stands for in Julia, and asks rc1 for the same
# thing: every declaration, binding, method and statement. Then the toy kernel runs each call on what was read: the code and the meanings of names are
# the image's alone, while the choice of a method, the builtins, types and memory are rc1's, as always on the toy. The first difference ends it.
module ReadBack

VERSION == v"1.14.0-rc1" || error("this is for Julia 1.14.0-rc1")
include("toy.jl")
const K = Toy

check(ok::Bool, what...) = ok || error(string(what...))

# ---- What `antt nf` prints: numbers, lists `a ∷ b ∷ []`, tuples `(a, b)`, records `record {k = a; l = b}`, and constructors with arguments

struct Term
    head::String
    args::Vector{Any}
end
Base.:(==)(a::Term, b::Term) = a.head == b.head && a.args == b.args

mutable struct Tokens
    all::Vector{SubString{String}}
    next::Int
end
Tokens(line) = Tokens([m.match for m in eachmatch(r"[(){},;]|[^\s(){},;]+", line)], 1)
peek(t::Tokens) = t.next <= length(t.all) ? t.all[t.next] : ""
take!(t::Tokens) = (t.next += 1; t.all[t.next-1])
expect(t::Tokens, s) = (x = take!(t); check(x == s, "expected ", s, ", found ", x))

function term(t::Tokens)
    x = application(t)
    peek(t) == "∷" || return x
    xs = Any[x]
    while peek(t) == "∷"
        take!(t)
        push!(xs, application(t))
    end
    check(pop!(xs) == Any[], "a list without an end")
    xs
end

function application(t::Tokens)
    x = atom(t)
    while !(peek(t) in ("", ")", "}", ",", ";", "∷"))
        push!(x.args, atom(t))
    end
    x
end

function atom(t::Tokens)
    s = take!(t)
    if s == "("
        xs = Any[term(t)]
        while peek(t) == ","
            take!(t)
            push!(xs, term(t))
        end
        expect(t, ")")
        return length(xs) == 1 ? xs[1] : Tuple(xs)
    elseif s == "record"
        fields = Dict{Symbol,Any}()
        expect(t, "{")
        while peek(t) != "}"
            peek(t) == ";" && take!(t)
            k = Symbol(take!(t))
            expect(t, "=")
            fields[k] = term(t)
        end
        take!(t)
        return fields
    end
    s == "[]" ? Any[] : all(isdigit, s) ? parse(UInt128, s) : Term(last(split(s, '.')), Any[])
end

function parsed(line)
    t = Tokens(line)
    x = term(t)
    check(peek(t) == "", "text after the end of a term")
    x
end

# ---- From terms to what they stand for

const IMAGE = Dict{Symbol,Any}()        # heap, types, modules, events

text(bytes) = String(UInt8[b for b in bytes])
present(t::Term) = (check(t.head == "some", "nothing where something should be"); t.args[1])

module_of(n) = n == 0 ? Core : n == 1 ? Base : n == 2 ? Main : let (name, around) = IMAGE[:modules][n+1]
    getglobal(module_of(around), Symbol(text(name)))::Module
end

"The type in rc1 whose declaration has this name in this module. The type of a function f is called #f, and only a closure's is a name in the module."
function declared(n)
    d = IMAGE[:types][n+1]
    name, m = text(d[:name]), module_of(d[:home])
    isdefinedglobal(m, Symbol(name)) ? getglobal(m, Symbol(name)) : typeof(getglobal(m, Symbol(chopprefix(name, "#"))))
end

const SAID = Dict{Int,Term}()
const THEIRS = Dict{Int,TypeVar}()      # rc1's own variables
const MADE = Dict{Int,TypeVar}()        # and those that only stand in for one, as long as nobody knows which it is
start(v::Term) = Int(v.args[1].args[1])
function tyvar(v::Term)
    k = start(v)
    check(get!(SAID, k, v) == v, "start ", k, " names two type variables")
    haskey(THEIRS, k) ? THEIRS[k] : get!(() -> TypeVar(Symbol(text(v.args[2])), ty(v.args[3]), ty(v.args[4])), MADE, k)
end

"From here on, these variables are rc1's own."
function bind(vars, theirs)
    check(length(vars) == length(theirs), length(vars), " type variables for ", length(theirs))
    empty!(MADE)        # their bounds may mention what now has another meaning
    for (v, w) in zip(vars, theirs)
        check(get!(THEIRS, start(v), w) === w, "start ", start(v), " is another variable than rc1's ", w)
        check(tyvar(v) === w && text(v.args[2]) == String(w.name) && ty(v.args[3]) == w.lb && ty(v.args[4]) == w.ub, "the variable ", w)
    end
end

function ty(t::Term)
    h, a = t.head, t.args
    h == "named" && return let T = declared(a[1]), ps = vals(a[2])
        T === Tuple ? Tuple{ps...} : isempty(ps) ? T : T{ps...}
    end
    h == "union" ? Union{ty(a[1]),ty(a[2])} : h == "bottom" ? Union{} : h == "every" ? UnionAll(tyvar(a[1]), ty(a[2])) :
        h == "var" ? tyvar(a[1]) : h == "vararg" ? Vararg{ty(a[1])} : h == "varargs" ? Vararg{ty(a[1]),val(a[2])} :
        h == "type" ? Type{val(a[1])} : h == "only" ? Core.TypeEgal{val(a[1])} : error("no type: ", h)
end

function vals(t::Term)
    xs = Any[]
    while t.head == "more"
        push!(xs, val(t.args[1]))
        t = t.args[2]
    end
    check(t.head == "empty", "a gap, or no list of values")
    xs
end

const OBJECTS = Dict{Int,Any}()
function object_at(k)
    haskey(OBJECTS, k) && return OBJECTS[k]
    o = only(o for (name, o) in IMAGE[:heap] if name.args[1] == k)
    T, cells = ty(o[:type]), o[:cells]
    if T === String
        bytes = UInt8[val(present(c)) for c in cells]
        check(bytes[end] == 0, "no zero byte at the end of start ", k)
        return OBJECTS[k] = String(bytes[1:end-1])
    end
    memory = T <: GenericMemory
    x = OBJECTS[k] = memory ? T(undef, length(cells)) : ccall(:jl_new_struct_uninit, Any, (Any,), T)
    for (i, c) in enumerate(cells)
        c.head == "none" && continue
        v = val(present(c))
        memory ? Core.memoryrefset!(memoryref(x, i), v, T <: AtomicMemory ? :monotonic : :not_atomic, true) :
            ccall(:jl_set_nth_field, Cvoid, (Any, Csize_t, Any), x, i - 1, v)
    end
    x
end

function val(v::Term)
    h, a = v.head, v.args
    h == "typ" && return let T = ty(a[1])
        T === Vararg{Any} ? Vararg : T      # the shapes have one term for both. In a tuple type both mean the same
    end
    h == "sym" && return Symbol(text(a[1]))
    T = ty(a[1])
    h == "def" && return T === Module ? module_of(a[2]) : T === Core.TypeName ? Base.unwrap_unionall(declared(a[2])).name : error("a definition's number")
    h == "ref" && return let x = object_at(a[2].args[1])
        check(x isa T, "a reference to ", T)
        x
    end
    h == "item" && return let whole = memoryref(object_at(a[2].args[1]))
        a[3] == 0 ? whole : memoryref(whole, Int(a[3]) + 1)
    end
    h == "ptr" && return (check(a[2].head == "nowhere", "a pointer"); reinterpret(T, UInt(a[3])))
    if h == "bits"
        U = only(U for U in (UInt8, UInt16, UInt32, UInt64, UInt128) if sizeof(U) == sizeof(T))
        return reinterpret(T, U(a[2]))
    end
    check(h == "struct", "no value: ", h)
    fields = vals(a[2])
    T === Core.SimpleVector ? Core.svec(fields...) : ccall(:jl_new_structv, Any, (Any, Ptr{Any}, UInt32), T, fields, length(fields))
end

# ---- Code

struct Lit
    value::Any
end
const SKIP = :skip

function arg(t::Term)
    h, a = t.head, t.args
    h == "slot" ? Core.SlotNumber(Int(a[1])) : h == "ssa" ? Core.SSAValue(Int(a[1])) : h == "static" ? Expr(:static_parameter, Int(a[1])) :
        h == "global" ? GlobalRef(module_of(a[1]), Symbol(text(a[2]))) : h == "lit" ? Lit(val(a[1])) : error("no operand: ", h)
end

"The name of a C function, or an operand that holds a pointer to one."
function c_name(t::Term)
    t.head == "lit" && t.args[1].head == "ptr" && t.args[1].args[2].head == "entry" || return arg(t)
    f = t.args[1].args[2].args[1]
    check(ty(t.args[1].args[1]) === Ptr{Nothing} && t.args[1].args[3] == 0, "a pointer to a C function")
    Expr(:tuple, Lit(f.head == "other" ? Symbol(text(f.args[1])) : Symbol(f.head)))
end

function rhs(t::Term)
    h, a = t.head, t.args
    h == "arg" && return a[1].head == "lit" && a[1].args[1].head == "ptr" && a[1].args[1].args[2].head == "entry" ? Expr(:foreignglobal, c_name(a[1])) : arg(a[1])
    h == "ccall" && return Expr(:foreigncall, c_name(a[1]), ty(a[2]), Core.svec(map(ty, a[3])...), 0, QuoteNode(:ccall), map(arg, a[4])...)
    h == "splatnew" && return Expr(:splatnew, arg(a[1]), arg(a[2]))
    h in ("isdefined", "copyast") && return Expr(Symbol(h), arg(a[1]))
    h in ("the_exception", "boundscheck") && return Expr(Symbol(h))
    head = get(Dict("call" => :call, "new" => :new, "preserve" => :gc_preserve_begin, "cfunction" => :cfunction), h, nothing)
    head === nothing && error("no expression: ", h)
    Expr(head, map(arg, a[1])...)
end

function stmt(t::Term)
    h, a = t.head, t.args
    h == "eval" ? rhs(a[1]) : h == "assign" ? Expr(:(=), Core.SlotNumber(Int(a[1])), rhs(a[2])) : h == "skip" ? SKIP :
        h == "goto" ? Core.GotoNode(Int(a[1])) : h == "gotoifnot" ? Core.GotoIfNot(arg(a[1]), Int(a[2])) : h == "return" ? Core.ReturnNode(arg(a[1])) :
        h == "newvar" ? Core.NewvarNode(Core.SlotNumber(Int(a[1]))) : h == "latestworld" ? Expr(:latestworld) :
        h == "enter" ? (a[2].head == "none" ? Core.EnterNode(Int(a[1])) : Core.EnterNode(Int(a[1]), arg(present(a[2])))) :
        h == "leave" ? Expr(:leave, fill(true, Int(a[1]))...) : h == "pop_exception" ? Expr(:pop_exception, Core.SSAValue(Int(a[1]))) :
        error("no statement: ", h)
end

"Is what was read the same as rc1's? What the shapes leave out by design (a C call's roots, its library and convention) isn't looked at."
function same(ours, @nospecialize(theirs))
    theirs isa QuoteNode && return ours isa Lit && same_value(ours.value, theirs.value)
    ours === SKIP && return theirs === nothing || theirs isa Expr && theirs.head in (:meta, :inbounds, :loopinfo, :gc_preserve_end, :aliasscope, :popaliasscope)
    ours isa Lit && return !(theirs isa Union{Expr,GlobalRef,Core.SlotNumber,Core.SSAValue}) && same_value(ours.value, theirs)
    typeof(ours) === typeof(theirs) || return false
    ours isa Core.GotoIfNot && return ours.dest == theirs.dest && same(ours.cond, theirs.cond)
    ours isa Core.ReturnNode && return isdefined(theirs, :val) && same(ours.val, theirs.val)
    ours isa Core.EnterNode && return ours.catch_dest == theirs.catch_dest && isdefined(ours, :scope) == isdefined(theirs, :scope) &&
        (!isdefined(ours, :scope) || same(ours.scope, theirs.scope))
    ours isa Expr || return ours === theirs
    ours.head === theirs.head || return false
    a, b = ours.args, theirs.args
    ours.head === :leave && return length(a) == count(!isnothing, b)
    ours.head === :foreignglobal && return same_name(a[1], b[1])
    if ours.head === :foreigncall
        n = length(b[3])
        return same_name(a[1], b[1]) && same_value(a[2], b[2]) && same_value(a[3], b[3]) && length(a) == 5 + n && all(i -> same(a[i], b[i]), 6:5+n)
    end
    length(a) == length(b) && all(i -> same(a[i], b[i]), eachindex(a))
end

"The same value, or an object of the same type that holds the same."
function same_value(@nospecialize(x), @nospecialize(y), seen = Base.IdSet{Any}())
    typeof(x) === typeof(y) || return false
    (x === y || x in seen) && return true
    x isa Union{Type,Core.SimpleVector} && return x == y
    (x isa Union{String,Module,Symbol,TypeVar} || isprimitivetype(typeof(x))) && return false
    ismutable(x) && push!(seen, x)
    x isa GenericMemory && return length(x) == length(y) &&
        all(i -> isassigned(x, i) == isassigned(y, i) && (!isassigned(x, i) || same_value(x[i], y[i], seen)), eachindex(x))
    x isa GenericMemoryRef && return Core.memoryrefoffset(x) == Core.memoryrefoffset(y) && same_value(x.mem, y.mem, seen)
    all(i -> isdefined(x, i) == isdefined(y, i) && (!isdefined(x, i) || same_value(getfield(x, i), getfield(y, i), seen)), 1:nfields(x))
end
function same_name(ours, @nospecialize(theirs))
    theirs isa Expr && theirs.head === :tuple && (theirs = theirs.args[1])
    theirs isa QuoteNode || return same(ours, theirs)
    name = theirs.value
    ours isa Expr && String(ours.args[1].value) in (String(name), replace(String(name), '.' => '_'))
end

# ---- The comparisons

function check_declaration(n, d)
    T = declared(n)
    u = Base.unwrap_unionall(T)::DataType
    names = Symbol[Symbol(text(x)) for x in d[:fields]]
    check(u.name.name === Symbol(text(d[:name])) && u.name.module === module_of(d[:home]), "the name of ", T)
    check(ty(present(d[:super])) == u.super, "the supertype of ", T)
    check(names == collect(u.name.names), "the fields of ", T)
    hidden = 0
    for (i, t) in enumerate(d[:types])
        ty(t) == u.types[i] && continue
        check(ty(t) === Any && u in (DataType, Core.TypeName, Method, Core.CodeInfo, Task, Module, Core.Binding, Core.BindingPartition, Core.MethodInstance),
            "the type of the field ", names[i], " of ", T)
        hidden += 1
    end
    check(length(d[:types]) == length(names), "the types of the fields of ", T)
    fields(ok) = [i - 1 for i in eachindex(names) if ok(u, i)]
    check(d[:consts] == (ismutabletype(u) ? fields(isconst) : []) && d[:atomics] == fields(Base.isfieldatomic), "constant and atomic fields of ", T)
    given, inline = length(names) - u.name.n_uninitialized, isodd(u.name.flags >> 2)        # C's `mayinlinealloc`
    check(d[:kind] == (isabstracttype(u) ? Term("abstract", []) : isprimitivetype(u) ? Term("primitive", [8 * sizeof(u)]) :
        Term(ismutabletype(u) ? "mutable" : inline ? "plain" : "boxed", [given])), "the kind of ", T)
    if d[:builtin].head == "none"
        check(!(u <: Core.Builtin && isdefined(u, :instance)), "no builtin for ", T)
    else
        ours, theirs = present(d[:builtin]).head, String(nameof(u.instance))
        check(ours == get(Dict("===" => "egal", "<:" => "subtype"), theirs, rstrip(theirs, '!')), "the builtin of ", T)
    end
    hidden
end

"Checks one method, and gives it back with the statements that were read."
function check_method(m, world)
    sig = ty(m[:sig])
    theirs = only(x.method for x in Base._methods_by_ftype(sig, -1, world) if x.method.sig == sig)
    b, info = present(m[:body]), Base.uncompressed_ir(theirs)
    vars, s = TypeVar[], theirs.sig
    while s isa UnionAll
        push!(vars, s.var)
        s = s.body
    end
    bind(b[:statics], vars)
    check(ty(m[:sig]) == theirs.sig, "the signature of ", theirs)
    for x in (m, b)
        check(text(x[:name]) == String(theirs.name) && module_of(x[:home]) === theirs.module, "the name of ", theirs)
    end
    check(endswith(String(theirs.file), text(b[:file])), "the file of ", theirs)
    check(b[:nargs] == theirs.nargs && b[:isva].head == string(theirs.isva), "the arguments of ", theirs)
    check([Symbol(text(x)) for x in b[:slots]] == info.slotnames, "the slots of ", theirs)
    object = only(o for (name, o) in IMAGE[:heap] if name == m[:object])
    check(ty(object[:type]) === Method && isempty(object[:cells]), "the object of ", theirs)
    check(isdefined(theirs, :generator) ? same_value(val(present(m[:generator])), theirs.generator) : m[:generator].head == "none",
        "the generator of ", theirs)
    check(length(b[:code]) == length(info.code), theirs, " has ", length(info.code), " statements, and here ", length(b[:code]))
    scopes = [Base.IRShow.buildLineInfoNode(info.debuginfo, theirs, i) for i in eachindex(info.code)]
    check(b[:lines] == [isempty(s) ? 0 : s[1].line for s in scopes], "the lines of ", theirs)
    code = Any[stmt(t) for t in b[:code]]
    for (i, s) in enumerate(info.code)
        check(same(code[i], s), "statement ", i, " of ", theirs, ": ", s, ", and here ", code[i])
    end
    theirs, code
end

# ---- The run

"A statement for the toy: each constant's name stands replaced by what it means in the image, so that the toy can't ask rc1. A variable stays."
function closed(@nospecialize(x), means)
    if x isa GlobalRef
        haskey(means, (x.mod, x.name)) || return GlobalRef(ReadBack, Symbol("not in the image: ", x))
        return isconst(x.mod, x.name) ? QuoteNode(means[(x.mod, x.name)]) : x
    end
    x === SKIP ? nothing : x isa Lit ? QuoteNode(x.value) :
        x isa Core.GotoIfNot ? Core.GotoIfNot(closed(x.cond, means), x.dest) : x isa Core.ReturnNode ? Core.ReturnNode(closed(x.val, means)) :
        x isa Core.EnterNode && isdefined(x, :scope) ? Core.EnterNode(x.catch_dest, closed(x.scope, means)) :
        x isa Expr && x.head === :isdefined ? x : x isa Expr ? Expr(x.head, Any[closed(a, means) for a in x.args]...) : x
end

"Runs a call on the toy, with the code that `K.SOURCES` holds and no other."
function run(means, @nospecialize(f), arguments, world)
    ended = K.run(f, arguments, world) do st
        fr = st.frames[end]
        s = fr.code.info.code[fr.pc]
        s isa Expr && s.head === :(=) && (s = s.args[2])
        if s isa Expr && s.head === :call && length(s.args) > 2 && K.value(fr, s.args[1]) isa Core.Builtin
            m, name = K.value(fr, s.args[2]), K.value(fr, s.args[3])
            m isa Module && name isa Symbol && check(haskey(means, (m, name)), "the image doesn't say what ", m, ".", name, " means")
        end
    end
    check(isempty(K.METHODS), "the run took code from rc1: ", K.METHODS)
    ended
end

function natively(@nospecialize(f), arguments)
    try
        false, Base.invokelatest(f, arguments...)
    catch e
        true, e
    finally
        K.forget_tasks()
    end
end

function main(program)
    Base.include_string(Main, read(program, String), basename(program))
    printed = readlines(stdin)
    yield()     # Julia's own tasks leave the queue, as they did before the export
    check(length(printed) == 3, "expected three lines: the image, and then the callee and the arguments, or the calls and the throws")
    Base.invokelatest(main, program, map(parsed, printed)...)
end

function main(program, image, second, third)
    world = Base.get_world_counter()
    merge!(IMAGE, image[:defs], Dict(:heap => image[:heap]))
    # an image of many programs has the globals as these leave them
    second isa Term || foreach(((f, _),) -> natively(val(f), []), [second; third])
    names = [Int(k.args[1]) for (k, _) in IMAGE[:heap]]
    places = [Int(present(o[:at])) for (_, o) in IMAGE[:heap]]
    sizes = [length(o[:cells]) for (_, o) in IMAGE[:heap]]
    check(issorted(names; lt = <=) && all(p -> p % 16 == 0 && p >= 2^32, places), "the names or the places of the objects")
    check(all(i -> places[i+1] >= places[i] + 16 + sizes[i], 1:length(places)-1), "two objects overlap")

    known = readlines(joinpath(@__DIR__, "known.txt"))
    check(all(i -> declared(i - 1) === Core.eval(Main, Meta.parse(known[i])), eachindex(known)), "the first declarations aren't those of known.txt")
    for (n, d) in enumerate(IMAGE[:types])
        T = declared(n - 1)
        bind(d[:params], T === Tuple ? [] : collect(TypeVar, Base.unwrap_unionall(T).parameters))
    end
    hidden = sum(check_declaration(n - 1, d) for (n, d) in enumerate(IMAGE[:types]))

    means, methods = Dict{Tuple{Module,Symbol},Any}(), Dict{Int,Any}()
    for (place, e) in enumerate(IMAGE[:events])
        if e.head == "means"
            m, name, meaning = module_of(e.args[1]), Symbol(text(e.args[2])), e.args[3]
            check(isempty(methods) && !haskey(means, (m, name)) && isconst(m, name) == (meaning.head == "constant"), "the binding of ", m, ".", name)
            cell = if meaning.head == "constant"
                meaning.args[1]
            else
                check(meaning.head == "variable" && ty(meaning.args[2]) == Core.get_binding_type(m, name), "the type of ", m, ".", name)
                only(only(o for (k, o) in IMAGE[:heap] if k == meaning.args[1])[:cells])
            end
            means[(m, name)] = val(present(cell))
            check(same_value(means[(m, name)], getglobal(m, name)), "what ", m, ".", name, " means")
        else
            check(e.head == "adds", "an event ", e.head)
            methods[place-1] = check_method(e.args[1], world)
        end
    end

    for (method, code) in values(methods)
        info = K.SOURCES[method] = copy(Base.uncompressed_ir(method))
        info.code = Any[closed(s, means) for s in code]
    end
    largest = argmax(m -> length(m[2]), collect(values(methods)))
    println(length(methods), " methods, and all their ", sum(m -> length(m[2]), values(methods)), " statements are rc1's (", largest[1].name, ": ",
        length(largest[2]), " here, ", length(Base.uncompressed_ir(largest[1]).code), " there)")
    println(length(IMAGE[:types]), " declarations (", hidden, " fields of the runtime's own types written `Any`) and ", length(means), " bindings are rc1's")

    if second isa Term
        f, given = val(second), Any[val(a) for a in third]
        steps, threw, answer = run(means, f, given, world)
        their_threw, theirs = natively(f, given)
        check(threw == their_threw && same_value(answer, theirs), "the run answers ", repr(answer), ", and rc1 ", repr(theirs))
        println("run from the image alone, `", f, "(", join(map(repr, given), ", "), ")` ", threw ? "throws " : "answers ", repr(answer), " after ",
            steps, " steps")
    else
        for (list, throws) in ((second, false), (third, true)), (f, end_) in list
            f, said = val(f), throws ? ty(end_) : val(end_)
            _, threw, x = run(means, f, Any[], world)
            their_threw, theirs = natively(f, [])
            check(threw == their_threw == throws, f, throws ? " doesn't throw" : " throws ", x)
            check(throws ? typeof(x) === typeof(theirs) === said : same_value(x, said) && same_value(theirs, said), f, " ends with ", x, " here, and with ",
                theirs, " in rc1. The image says ", said)
        end
        println("run from the image alone and in rc1, all ", length(second), " calls answer as it says, and all ", length(third), " throws throw as it says")
    end
end

end

ReadBack.main(ARGS...)
