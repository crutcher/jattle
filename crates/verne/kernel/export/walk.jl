# Writes rc1's own heap as an image: every object that `Main`, `Core` and `Base` reach, laid out as rc1 lays it out, at the
# addresses it will have in the kernel. Loaded into a module of its own that `Main` doesn't name, so that it isn't in the image.
#
# The file is 64-bit words: MAGIC, the count of words, BASE, the count of roots, the roots (`Roots` in src/kernel.rt has their
# order), and then memory from BASE on.

# what a program finds when it begins: the world, and the number of the next `gensym`; before anything of this file is defined
const (WORLD, GENSYM) = (Base.get_world_counter(), parse(UInt64, string(gensym())[3:end]))
const BASE = UInt64(0x10000)
const MAGIC = UInt64(0x31454e52454b4c4a)          # "JLKERNE1"

const words = UInt64[]                            # memory, from BASE on
const place = Dict{UInt64,UInt64}()               # rc1's address => the kernel's
const work = Tuple{UInt64,UInt64}[]
const CURRENT = Ref{Any}(nothing)                 # whose fields are being visited
const from = Dict{UInt64,UInt64}()                # who reached an object first
const keep = Any[]                                # objects made here, kept alive
const dropped = Dict{String,Int}()                # what isn't carried over, by name: the ledger's first part
const count_by_type = Dict{Any,Tuple{Int,Int}}()
const methods_seen = Method[]

drop(what::String) = (dropped[what] = get(dropped, what, 0) + 1; UInt64(0))
raw(p::UInt64, i) = unsafe_load(Ptr{UInt64}(p), i + 1)               # word i of what is at p
object(p::UInt64) = unsafe_pointer_to_objref(Ptr{Cvoid}(p))
address(@nospecialize x) = UInt64(ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), x))

# Room for `n` words of payload after a tag, on a 16-byte boundary.
function room(tag::UInt64, n::Int)
    isodd(length(words)) || push!(words, 0)       # the tag goes on an odd word, the payload on an even one
    while iseven(length(words)); push!(words, 0); end
    push!(words, tag)
    at = length(words)
    resize!(words, at + n)
    for i in at+1:at+n; @inbounds words[i] = 0; end
    BASE + 8at
end
slot(at::UInt64) = Int((at - BASE) >> 3) + 1
put!(at::UInt64, i, v::UInt64) = (words[slot(at)+i] = v; nothing)
function put_bytes!(at::UInt64, from::UInt64, n::Int)
    GC.@preserve words unsafe_copyto!(Ptr{UInt8}(pointer(words, slot(at & ~UInt64(7)))) + (at & 7), Ptr{UInt8}(from), n)
    nothing
end

struct Layout; size::UInt32; nfields::UInt32; npointers::UInt32; first_ptr::Int32; alignment::UInt16; flags::UInt16; end
layout(T::DataType) = unsafe_load(Ptr{Layout}(T.layout))
function layout_bytes(l::Layout)
    w = 2 << ((l.flags >> 1) & 3)
    20 + Int(l.nfields) * w + Int(l.npointers) * (w >> 1)
end
is_boxed(l::Layout) = (l.flags >> 3) & 1 == 1
is_union(l::Layout) = (l.flags >> 4) & 1 == 1

const table_type = typeof(Core.methodtable)

# Whether an object is left out: inferred and compiled code.
left_out(@nospecialize x) = x isa Core.CodeInstance || x isa Core.MethodInstance

function visit(p::UInt64)
    p == 0 && return p
    known = get(place, p, UInt64(0))
    known == 0 || return known
    x = object(p)
    T = typeof(x)
    left_out(x) && return drop(string(nameof(T)))
    if x === @__MODULE__()
        println(stderr, "the exporter itself is reached:")
        q = address(CURRENT[])
        for _ in 1:12
            q == 0 && break
            y = object(q); println(stderr, "   from a ", typeof(y), "  ", first(replace(repr(y), '\n' => ' '), 150))
            q = get(from, q, UInt64(0))
        end
    end
    CURRENT[] === nothing || (from[p] = address(CURRENT[]))
    n = payload(p, x, T)
    at = room(UInt64(0), n)
    place[p] = at
    words[slot(at)-1] = visit(address(T))
    a, b = get(count_by_type, T, (0, 0))
    count_by_type[T] = (a + 1, b + n + 2)
    push!(work, (p, at))
    at
end

name_length(p::UInt64) = Int(ccall(:strlen, Csize_t, (Ptr{UInt8},), Ptr{UInt8}(p + 24)))

function memory_bytes(p::UInt64, T::DataType)
    n = Int(raw(p, 0)); l = layout(T)
    is_boxed(l) ? 8n : is_union(l) ? n * Int(l.size) + n : n * Int(l.size)
end

# How many words an object's payload has.
function payload(p::UInt64, @nospecialize(x), @nospecialize(T))
    x isa Symbol && return 3 + (name_length(p) + 8) >> 3
    x isa Core.SimpleVector && return 1 + length(x)
    x isa String && return 1 + (Int(raw(p, 0)) + 8) >> 3
    T.name === GenericMemory.body.body.body.name && return 2 + (memory_bytes(p, T) + 7) >> 3
    x isa Module && return 13
    x isa Union{} && return 0
    x isa Array && return 2 + ndims(x)
    (Int(layout(T).size) + 7) >> 3
end

function fill!(p::UInt64, at::UInt64)
    x = object(p); T = typeof(x)
    if x isa Symbol
        push!(symbol_places, p)
        put!(at, 1, UInt64(name_length(p))); put!(at, 2, raw(p, 2)); put_bytes!(at + 24, p + 24, name_length(p))
    elseif x isa Core.SimpleVector
        put!(at, 0, raw(p, 0))
        for i in 1:length(x); put!(at, i, visit(raw(p, i))); end
    elseif x isa String
        put!(at, 0, raw(p, 0)); put_bytes!(at + 8, p + 8, Int(raw(p, 0)))
    elseif T.name === GenericMemory.body.body.body.name
        fill_memory!(p, at, T)
    elseif x isa Module
        fill_module!(p, at, x)
    elseif x isa Array
        fill_ref!(p, at, 0, typeof(getfield(x, :ref)))
        for i in 1:ndims(x); put!(at, 1 + i, raw(p, 1 + i)); end
    else
        fill_struct!(p, at, x, T)
    end
    nothing
end

function fill_memory!(p::UInt64, at::UInt64, T::DataType)
    n = Int(raw(p, 0)); data = raw(p, 1); l = layout(T)
    put!(at, 0, UInt64(n)); put!(at, 1, at + 16)
    if is_boxed(l)
        for i in 0:n-1; put!(at, 2 + i, visit(raw(data, i))); end
    else
        put_bytes!(at + 16, data, memory_bytes(p, T))
        E = T.parameters[2]
        if !is_union(l) && l.npointers > 0
            for i in 0:n-1; fill_fields!(data + i * l.size, at + 16 + i * l.size, E); end
        elseif !is_union(l) && has_address(E)
            for i in 0:n-1; fill_fields!(data + i * l.size, at + 16 + i * l.size, E); end
        end
    end
end

# A `MemoryRef` at p, whose first word points into its memory (or is a count, for unions and elements of no size).
function fill_ref!(p::UInt64, at::UInt64, i, @nospecialize(R))
    memory = raw(p, 1)
    put!(at, i + 1, visit(memory))
    memory == 0 && return
    l = layout(typeof(object(memory)))
    first = raw(p, 0)
    put!(at, i, is_union(l) || l.size == 0 ? first : visit(memory) + 16 + (first - raw(memory, 1)))
end

# A module, in words of the kernel's own: name, parent, bindings (a simple vector), the list of what it uses, file, line, the
# build's id (two words), its uuid (two), marks (1: it re-exports; 2: a top module), counter with edition, and its hash.
# The list: how many, and then for each a module, the first and last world, and marks.
const USINGS = 64; const IDS = USINGS + 8 * 32
const modules_seen = Any[]
function fill_module!(p::UInt64, at::UInt64, m::Module)
    push!(modules_seen, m)
    IDS == 320 && unsafe_load(Ptr{NTuple{2,UInt64}}(p + IDS)) == reinterpret(NTuple{2,UInt64}, ccall(:jl_module_build_id, UInt128, (Any,), m)) ||
        error("a module's record isn't where the exporter takes it to be")
    put!(at, 0, visit(address(nameof(m)))); put!(at, 1, visit(address(parentmodule(m))))
    all = Any[b for b in unsafe_load(Ptr{Any}(p + 16)) if b isa Core.Binding]
    push!(keep, Core.svec(all...)); put!(at, 2, visit(address(keep[end])))
    n = Int(raw(p, 8)) >> 2; items = raw(p, 10)
    list = room(UInt64(0), 1 + 4n); put!(at, 3, list); put!(list, 0, UInt64(n))
    for i in 0:n-1
        put!(list, 1 + 4i, visit(raw(items, 4i)))
        for j in 1:3; put!(list, 1 + 4i + j, raw(items, 4i + j)); end
    end
    put!(at, 4, visit(raw(p, 4))); put!(at, 5, raw(p, 5) & 0xffffffff)
    for i in 0:3; put!(at, 6 + i, raw(p + IDS, i)); end
    put!(at, 10, UInt64(unsafe_load(Ptr{UInt8}(p + IDS + 50)) != 0) | UInt64(unsafe_load(Ptr{UInt8}(p + IDS + 47)) != 0) << 1 |
        # whether inference is off here (0), and how many methods it looks at: -1 for no answer
        UInt64(ccall(:jl_get_module_infer, Cint, (Any,), m) % UInt8) << 8 | UInt64(ccall(:jl_get_module_max_methods, Cint, (Any,), m) % UInt8) << 16)
    put!(at, 11, m === Main ? raw(p + IDS, 4) >> 32 << 32 | 1 : raw(p + IDS, 4)) # the exporter counts in Main too
    put!(at, 12, UInt64(objectid(m)))
end

# Whether a plain type holds a `Ptr`, which means nothing in another process.
has_address(@nospecialize T) = T isa DataType && (T <: Ptr || (isconcretetype(T) && any(has_address, fieldtypes(T))))

# Whether field `i` holds its value in place: the low bit of its record says that it is a pointer.
function is_inline(T::DataType, i)
    l = layout(T); w = 2 << ((l.flags >> 1) & 3)
    unsafe_load(Ptr{UInt8}(T.layout) + 20 + (i - 1) * w) & 1 == 0
end

# The fields of a value of type T at p, copied to `at` already as bytes: pointers move, addresses of C's are dropped.
function fill_fields!(p::UInt64, at::UInt64, @nospecialize(T))
    T isa DataType || return
    if T <: Ptr
        if CURRENT[] isa BigInt
            # a number's limbs: they come along
            x = CURRENT[]
            limbs = room(UInt64(0), max(1, Int(x.alloc)))
            put_bytes!(limbs, UInt64(x.d), 8abs(Int(x.size)))
            return put!(at, 0, limbs)
        end
        unsafe_load(Ptr{UInt64}(p)) in (0, typemax(UInt64)) || store_word!(at, drop(string("a Ptr in a ", typeof(CURRENT[]))))
        return
    end
    if T.name === GenericMemoryRef.body.body.body.name
        fill_ref_at!(p, at)
        return
    end
    for i in 1:fieldcount(T)
        o = fieldoffset(T, i)
        if !is_inline(T, i)
            store_word!(at + o, visit(unsafe_load(Ptr{UInt64}(p + o))))
        else
            fill_fields!(p + o, at + o, fieldtype(T, i))
        end
    end
end
store_word!(at::UInt64, v::UInt64) = (at & 7 == 0 || error("a pointer off its boundary"); put!(at, 0, v))
function fill_ref_at!(p, at)
    fill_ref!(p, at, 0, nothing)
end

const EMPTY = Core.svec()

function fill_struct!(p::UInt64, at::UInt64, @nospecialize(x), T::DataType)
    size = Int(layout(T).size)
    size == 0 && return
    x isa Core.CodeInfo && return fill_code!(p, at, x, T)
    if x isa Core.TypeName
        fill_skipping!(p, at, T, SKIP[T])
        put!(at, 4, field_bits(raw(p, 4), x)); put!(at, 5, field_bits(raw(p, 5), x))
        put!(at, 8, visit(address(EMPTY))); put!(at, 9, visit(address(EMPTY))); put!(at, 10, UInt64(0))
        return
    end
    put_bytes!(at, p, size)
    fill_fields!(p, at, T)
    if x isa DataType
        put!(at, 5, copy_layout(raw(p, 5)))
        put!(at, 6, (raw(p, 6) & 0x0000ffffffffffff) | short_form(x) << 48)
        has_parameters(x) && push!(datatypes, x)
    end
    nothing
end
# Two spare bytes of a type's record, for the kernel: whether a value of it is held as its bits (1), and its size.
function short_form(@nospecialize T)
    T.layout == C_NULL && return UInt64(0)
    l = layout(T)
    held = isbitstype(T) && 0 < l.size <= 8 && !(T <: GenericMemory)
    held ? UInt64(1) | UInt64(l.size) << 8 : UInt64(0)
end
has_parameters(T::DataType) = length(T.parameters) > 0
const datatypes = Any[]
const symbol_places = Set{UInt64}()
field_bits(p::UInt64, n::Core.TypeName) = p == 0 ? p : copy_bytes(p, 4 * ((length(n.names) + 31) >> 5))
copy_layout(p::UInt64) = p == 0 ? p : copy_bytes(p, layout_bytes(unsafe_load(Ptr{Layout}(p))))
function copy_bytes(p::UInt64, n::Int)
    get!(place, p | 1) do
        at = room(UInt64(0), (n + 7) >> 3)
        put_bytes!(at, p, n)
        at
    end
end

fill_code!(p, at, x, T) = (put_bytes!(at, p, Int(layout(T).size)); fill_fields!(p, at, T))

# Fields that aren't carried over: caches, inferred and compiled code, back edges.
const SKIP = Dict{Any,Vector{Symbol}}(
    Method => [:specializations, :speckeyset, :unspecialized, :invokes, :roots, :root_blocks],
    Core.Binding => [:backedges],
    Core.TypeName => [:cache, :linearcache, :partial],
    table_type => [:cache, :backedges, :contributors],
    WeakRef => [:value],
)

# A method's fields: its code uncompressed, and none of the caches.
function fill_method!(p::UInt64, at::UInt64, m::Method)
    T = Method
    put_bytes!(at, p, Int(layout(T).size))
    for i in 1:fieldcount(T)
        o = fieldoffset(T, i); is_inline(T, i) && continue
        name = fieldname(T, i)
        v = if name in SKIP[Method]
            name === :specializations ? visit(address(EMPTY)) : UInt64(0)
        elseif name === :source && isdefined(m, :source) && m.source !== nothing
            code = Base.uncompressed_ir(m); push!(keep, code); visit(address(code))
        else
            visit(raw(p, Int(o >> 3)))
        end
        put!(at, Int(o >> 3), v)
    end
    push!(methods_seen, m)
end

function fill_skipping!(p::UInt64, at::UInt64, T::DataType, skip)
    put_bytes!(at, p, Int(layout(T).size))
    for i in 1:fieldcount(T)
        o = fieldoffset(T, i)
        if fieldname(T, i) in skip
            is_inline(T, i) || put!(at, Int(o >> 3), UInt64(0))
        elseif is_inline(T, i)
            fill_fields!(p + o, at + o, fieldtype(T, i))
        else
            put!(at, Int(o >> 3), visit(raw(p, Int(o >> 3))))
        end
    end
end

function drain()
    while !isempty(work)
        p, at = pop!(work)
        x = object(p); T = typeof(x)
        CURRENT[] = x
        if x isa Method; fill_method!(p, at, x)
        elseif x === defs; fill_root!(p, at)
        elseif x isa Core.TypeName; fill_struct!(p, at, x, T)
        elseif haskey(SKIP, T); fill_skipping!(p, at, T, SKIP[T])
        else fill!(p, at) end
    end
end

# The method table goes along as it is, a tree of `TypeMapLevel`s and lists of `TypeMapEntry`s (src/dispatch/typemap.rt says how it
# works), but for what the exporter's own functions have in it. Those are found under keys of their own at the root: pairs of
# its tables, which are left out.
const defs = Core.methodtable.defs::Core.TypeMapLevel
const left_out_entries = Ref(0)
function entries(x, found::Vector{Any} = Any[])
    if x isa Core.TypeMapEntry
        while x !== nothing; push!(found, x); x = x.next; end
    elseif x isa Core.TypeMapLevel
        for i in 1:fieldcount(Core.TypeMapLevel); entries(getfield(x, i), found); end
    elseif x isa Memory{Any}
        for i in 3:2:length(x); isassigned(x, i) && entries(x[i], found); end
    end
    found
end
is_own(e) = (e.func::Method).module === @__MODULE__()
function without_own(table::Memory{Any})
    any(is_own, entries(table)) || return table
    kept = Memory{Any}(undef, length(table)); n = 0
    for i in 2:2:length(table)
        isassigned(table, i) || break
        own = count(is_own, entries(table[i+1]))
        left_out_entries[] += own
        if own == 0
            kept[2n+2] = table[i]; kept[2n+3] = table[i+1]; n += 1
        elseif own != length(entries(table[i+1]))
            error("a method of the exporter's own is filed with others")
        end
    end
    # the index: for each key 1 + its pair's number, at the first free place from the one that its object id names (smallintset.c)
    old = table[1]; index = Base.fill!(similar(old), 0)
    most = length(index) <= 1024 ? 16 : length(index) >> 6
    for p in 0:n-1
        at = objectid(kept[2p+2]) & (length(index) - 1); far = 0
        while index[at+1] != 0; at = (at + 1) & (length(index) - 1); far += 1; end
        far <= most || error("a key too far from its place in an index")
        index[at+1] = p + 1
    end
    kept[1] = index
    kept
end
function fill_root!(p::UInt64, at::UInt64)
    for i in 1:fieldcount(Core.TypeMapLevel)
        x = getfield(defs, i)
        if x isa Memory{Any}; x = without_own(x); push!(keep, x) end
        put!(at, i - 1, visit(address(x)))
    end
end

# Every method of the global table that is still valid, oldest first.
function all_methods()
    found = Method[]; world = Base.get_world_counter()
    Base.visit(Core.methodtable) do m
        m.module === @__MODULE__() || push!(found, m)
    end
    sort!(found; by = m -> m.primary_world)
end

# Tables that Julia has in C: Unicode's categories and widths as runs of code points (the first of each run, then its values), and what
# the reader says of operators: a name, then 1 if it is one, 2 if it is a syntactic one, 4 if a unary one, 8 if both unary and binary,
# and its precedence from bit 8 on.
# a loop, not a comprehension: that would leave a closure of this module in Base's caches
function column(rows, i)
    out = Memory{UInt8}(undef, length(rows))
    for j in eachindex(rows); out[j] = rows[j][i]; end
    out
end
function unicode_tables()
    starts = UInt32[]; rows = NTuple{4, UInt8}[]; cases = UInt32[]
    for c in UInt32(0):UInt32(0x10ffff)
        # `utf8proc_property_t`: two bytes of bit fields after nine numbers and three fields of 16 bits
        classes = unsafe_load(ccall(:utf8proc_get_property, Ptr{UInt8}, (UInt32,), c), 22)
        row = (UInt8(ccall(:utf8proc_category, Cint, (UInt32,), c)), UInt8(ccall(:utf8proc_charwidth, Cint, (UInt32,), c)),
               classes & 0x3f, classes >> 6)
        (c == 0 || row != rows[end]) && (push!(starts, c); push!(rows, row))
        u = ccall(:utf8proc_toupper, UInt32, (UInt32,), c); l = ccall(:utf8proc_tolower, UInt32, (UInt32,), c)
        t = ccall(:utf8proc_totitle, UInt32, (UInt32,), c)
        u == l == t == c || push!(cases, c, u, l, t)
    end
    Core.svec(Memory{UInt32}(starts), column(rows, 1), column(rows, 2), column(rows, 3), column(rows, 4), Memory{UInt32}(cases))
end
function operator_table()
    out = Any[]
    seen = Set{Symbol}(); more = Symbol[]
    function row(s, always = false)
        s in seen && return
        push!(seen, s)
        occursin('\0', string(s)) && return
        bits = Int(Base.isoperator(s)) | Int(ccall(:jl_is_syntactic_operator, Cint, (Cstring,), s)) << 1 |
               Int(Base.isunaryoperator(s)) << 2 | Int(Base.is_unary_and_binary_operator(s)) << 3 | Int(Base.operator_precedence(s)) << 8
        # `in` and `isa` are no operators, and have a precedence
        bits == 0 && !always || push!(out, s, bits)
    end
    foreach(row, Symbol[Symbol(string(k)) for k in values(Base.JuliaSyntax._kind_int_to_str)])
    foreach(row, names(Base; all = true)); foreach(row, names(Core; all = true))
    # Unicode's operators, which Base mostly doesn't define
    for c in 0xa1:0x1ffff
        isvalid(Char, c) && Base.isoperator(Symbol(Char(c))) && row(Symbol(Char(c)))
    end
    # an operator's updating and dotted forms are names of their own
    for s in out
        s isa Symbol && Base.isoperator(s) && push!(more, Symbol(s, "="), Symbol(".", s), Symbol(".", s, "="))
    end
    # with those that aren't operators, since their first character would leave that open
    foreach(s -> row(s, true), more)
    Core.svec(out...)
end

# Bodies of generated functions, made here because the lowerer needs them to lower anything, a generator's result included: those of
# rc1's own specializations for exact types, and `SEEDS`, which the front end reached first when it ran on the kernel.
# Four entries each: the method, the call's types, the static parameters, the code.
const SEEDS = Any[
    Tuple{typeof(ntuple), Returns{Bool}, Val{1}},
    Tuple{typeof(ntuple), Base.var"#cvt1#convert##0"{Tuple{Int64, Int64}, Tuple{UInt32, UInt32}}, Val{2}},
]
function generated_bodies()
    world = Base.get_world_counter()
    seeds = Core.MethodInstance[Base.specialize_method(Base._which(T; world)) for T in SEEDS]
    out = Any[]; failed = 0
    all = Core.MethodInstance[]
    Base.visit(Core.methodtable) do m
        isdefined(m, :generator) || return
        for mi in Base.specializations(m)
            mi !== nothing && Base.isdispatchtuple(mi.specTypes) && push!(all, mi)
        end
    end
    for mi in unique!(append!(all, seeds))
        code = try
            ccall(:jl_code_for_staged, Any, (Any, UInt, Ptr{Cvoid}), mi, world, C_NULL)
        catch
            failed += 1
            continue
        end
        push!(out, mi.def, Core.svec(mi.specTypes.parameters...), mi.sparam_vals, code)
    end
    println(stderr, length(out) ÷ 4, " bodies of generated functions, ", failed, " generators failed")
    Core.svec(out...)
end

# Answers of type inference that `collect` and broadcasting ask for, for the exact types that rc1's own image has them for:
# the function, the types of its arguments, and `Core.Compiler.return_type`'s answer.
function inferred_types()
    out = Any[]
    for f in (Base._iterator_upper_bound, Base.Broadcast._bc_eltype)
        Base.visit(Core.methodtable) do m
            m.name === nameof(f) || return
            for mi in Base.specializations(m)
                (mi === nothing || !Base.isdispatchtuple(mi.specTypes)) && continue
                types = mi.specTypes.parameters[2:end]
                push!(out, f, Core.svec(types...), Core.Compiler.return_type(f, Tuple{types...}))
            end
        end
    end
    println(stderr, length(out) ÷ 3, " answers of type inference")
    Core.svec(out...)
end

# rc1's own answers of type inference, as its image keeps them: for each specialization of a method, the types of its result and of
# its exceptions, its effects, and what the answer rests on. Without the inferred code. In words: how many, and then for each
#   method, types of the call, static parameters, result, exception, constant or 0, first world, effects with flags, hash, edges
# where edges are: how many, and then either the type of a call that was looked up, or 8i + 1 for the answer number i that was used.
const ANSWER = 10
# whether a type has one of the exporter's own in it: rc1 has answers about those too
ours(@nospecialize x) = x isa DataType ? x.name.module === @__MODULE__() || any(ours, x.parameters) :
    x isa UnionAll ? ours(x.body) || ours(x.var) : x isa Union ? ours(x.a) || ours(x.b) : x isa TypeVar ? ours(x.ub) :
    x isa Core.TypeofVararg ? isdefined(x, :T) && ours(x.T) : x isa Core.TypeEq || x isa Core.TypeEgal ? ours(x.T) : false
function inference_cache()
    found = Core.CodeInstance[]
    Base.visit(Core.methodtable) do m
        haskey(place, address(m)) || return
        for mi in Base.specializations(m)
            (mi === nothing || !isdefined(mi, :cache) || ours(mi.specTypes)) && continue
            ci = mi.cache
            while true
                if ci.owner === nothing && ci.max_world == typemax(UInt) && isdefined(ci, :rettype) && isdefined(ci, :exctype) && ci.min_world <= WORLD
                    push!(found, ci)
                    break
                end
                isdefined(ci, :next) || break
                ci = ci.next
            end
        end
    end
    number = IdDict{Any,Int}(ci.def => i - 1 for (i, ci) in enumerate(found))
    table = room(UInt64(0), 1 + ANSWER * length(found))
    put!(table, 0, UInt64(length(found)))
    total, kept, most = Ref(0), Ref(0), Ref(0)
    see(@nospecialize x) = (push!(keep, x); visit(address(x)))
    for (i, ci) in enumerate(found)
        mi = ci.def; at = table + 8 + 8 * ANSWER * (i - 1)
        const_ = isdefined(ci, :rettype_const) ? see(ci.rettype_const) : UInt64(0)
        gone = isdefined(ci, :rettype_const) && const_ == 0
        put!(at, 0, gone ? UInt64(0) : visit(address(mi.def))); put!(at, 1, see(mi.specTypes)); put!(at, 2, see(mi.sparam_vals))
        put!(at, 3, see(ci.rettype)); put!(at, 4, see(ci.exctype)); put!(at, 5, const_); put!(at, 6, UInt64(ci.min_world))
        # the effects; whether it is a constant to call, whether the image has machine code for it, whether it is short enough to inline
        api = ccall(:jl_invoke_api, Cint, (Any,), ci)
        code = isdefined(ci, :inferred) ? ci.inferred : nothing
        cost = code isa UInt8 ? ccall(:jl_decode_inlining_cost, UInt16, (UInt8,), code) :
               code isa Union{String,Core.CodeInfo} ? ccall(:jl_ir_inlining_cost, UInt16, (Any,), code) : typemax(UInt16)
        put!(at, 7, UInt64(ci.ipo_purity_bits) | UInt64(api == 2) << 32 | UInt64(api in (-1, 1, 3)) << 33 | UInt64(cost != typemax(UInt16)) << 34 |
                    UInt64(ccall(:jl_encode_inlining_cost, UInt8, (UInt16,), cost)) << 40)
        put!(at, 8, UInt64(ccall(:jl_type_hash, UInt, (Any,), mi.specTypes)))
        edges = UInt64[]
        used(@nospecialize e) = (e isa Core.CodeInstance && (e = e.def); e isa Core.MethodInstance && haskey(number, e) && push!(edges, UInt64(8number[e] + 1)))
        list = ci.edges; k = 1
        while k <= length(list)
            e = list[k]
            if e isa Int
                push!(edges, see(list[k+1]))
                for j in k+2:k+1+abs(e); used(list[j]); end
                k += 2 + abs(e)
            elseif e isa Core.MethodInstance || e isa Core.CodeInstance
                d = e isa Core.CodeInstance ? e.def : e
                d isa Core.MethodInstance && push!(edges, see(d.specTypes))
                used(e); k += 1
            elseif e isa Core.Binding || e isa Method || e isa Core.PossiblyAmbiguous
                k += 1
            elseif !(e isa Type)
                error("an edge of an unknown kind, ", typeof(e))
            else                                  # `invoke` with a type: the type, and what it found
                push!(edges, see(e)); k < length(list) && used(list[k+1])
                k += 2
            end
        end
        total[] += length(edges); unique!(edges); kept[] += length(edges); most[] = max(most[], length(edges))
        block = room(UInt64(0), 1 + length(edges))
        put!(block, 0, UInt64(length(edges)))
        for j in 1:length(edges); put!(block, j, edges[j]); end
        put!(at, 9, block)
    end
    println(stderr, length(found), " answers in inference's cache; edges: ", (total[], kept[], most[]), " words so far ", length(words))
    drain()
    println(stderr, "after what they reach: ", length(words))
    table
end

# `extra`: objects to carry along, such as questions with rc1's answers for a test.
function write_image(path::String, extra::Vector{Any} = Any[])
    GC.enable(false)
    # tasks that Julia's start left in the queue get to where they wait for the outside
    while !isempty(Base.workqueue_for(1)); yield(); end
    # each thread's scheduler task is made when it is first needed
    let once = Base.get_sched_task
        @atomic :release once.ss = Core.AtomicMemory{UInt8}(undef, 0)
        @atomic :release once.xs = typeof(once.xs)(undef, 0)
    end
    # Julia's own hook for the end that closes its profiler's channel to the outside, which no kernel has
    filter!(f -> !startswith(string(nameof(typeof(f))), "#start_profile_listener"), Base.atexit_hooks)
    # the packages that are loaded: `using` finds them in the image, by a table that Base has for the purpose
    packages = Base.PkgId[id for id in keys(Base.loaded_modules) if !(id.name in ("Main", "Base", "Core"))]
    Base.PRERESOLVED[] = Base.PreresolvedTable([Base.PreresolvedPkg(Base.PkgId(Main), packages, nothing, nothing, UInt128(0), nothing)])
    names = Core.svec((ccall(:jl_symbol, Any, (Cstring,), unsafe_string(ccall(:jl_intrinsic_name, Cstring, (Cint,), i)))
                       for i in 0:findfirst(i -> unsafe_string(ccall(:jl_intrinsic_name, Cstring, (Cint,), i)) == "invalid", 0:1000)-2)...)
    table = Core.svec(all_methods()...)
    questions = Core.svec(extra...)
    push!(keep, names, table, questions)
    roots = Any[Main, Base, Core, table, names, current_task(), EMPTY, nothing, Core.methodtable, questions]
    found = UInt64[visit(address(x)) for x in roots]
    drain()
    tables = Any[unicode_tables(), operator_table(), (), generated_bodies(), Base.JLOptions(), inferred_types()]
    more = UInt64[visit(address(x)) for x in tables]
    push!(keep, tables)
    drain()
    # the option strings that name rc1 itself, which `julia_cmd` puts together
    options = Base.JLOptions()
    for name in (:julia_bindir, :julia_bin, :image_file, :cpu_target)
        text = unsafe_string(getfield(options, name)); push!(keep, text)
        put!(more[5], fieldoffset(Base.JLOptions, Base.fieldindex(Base.JLOptions, name)) ÷ 8, visit(address(text)) + 8)
    end
    drain()
    before = length(words)
    cache = inference_cache()
    println(stderr, "inference's cache: ", 8(length(words) - before) >> 20, " MB")
    # everything is reached now: the lists of all types with parameters, and of all symbols
    push!(keep, Core.svec(datatypes...)); push!(found, visit(address(keep[end]))); drain()
    symbols = Any[object(p) for p in keys(place) if p in symbol_places]
    push!(keep, Core.svec(symbols...)); push!(found, visit(address(keep[end]))); drain()
    late = count(m -> m.primary_world > WORLD, methods_seen)
    late == 0 || error(late, " methods are newer than the program's world")
    push!(found, UInt64(WORLD))
    append!(found, more)
    push!(keep, Core.svec(modules_seen...)); push!(found, visit(address(keep[end]))); drain()
    push!(found, cache)
    push!(found, GENSYM)
    open(path, "w") do io
        write(io, MAGIC, UInt64(length(words)), BASE, UInt64(length(found)), found, words)
    end
    println(stderr, length(place), " objects, ", 8length(words) >> 20, " MB, ", length(table), " methods in the table, ",
            length(methods_seen), " in the image")
    println(stderr, "the method table: ", length(entries(defs)) - left_out_entries[], " entries, and ", left_out_entries[], " of the exporter's own left out")
    println(stderr, "not carried over: ", sort!(collect(dropped); by = last, rev = true))
    for (T, (n, w)) in first(sort!(collect(count_by_type); by = p -> -p[2][2]), 25)
        println(stderr, lpad(n, 9), lpad(8w >> 10, 9), " KB  ", T)
    end
end
