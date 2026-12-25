# Count the results that consult inference, in Julia 1.14.0-rc1, without building Julia.
#
#   julia +1.14.0-rc1 --startup-file=no -L docs/frontier/reviews/06/counter.jl PROGRAM.jl
#
# with `COUNT_OUT` naming the file to append records to, and `COUNT_PROGRAM` the program's label.
# `count_corpus.jl` runs it over the corpora.
#
# It does two things, both by `Base.eval` from this file (RFC 06, Follow-up work item 1):
#
# 1. **Each site that takes an element type from inference is redefined** with rc1's own body
#    (copied from `base/` at tag v1.14.0-rc1, line numbers below) plus one call to `rec`, which
#    records the result: the site, whether the site consulted `_return_type` (the `f isa Type` branch
#    of `@default_eltype` doesn't), whether the result is empty, and its element type.
#    - `collect(::Generator)`, `array.jl:834` (comprehensions);
#    - `_collect`, `array.jl:855,858` (`map`, `collect`);
#    - broadcast's `copy`, `broadcast.jl:948`;
#    - `_Set`, `set.jl:61`; `unique`, `set.jl:225`; `dict_with_eltype`, `abstractdict.jl:644-651`;
#      `findall(f, A)`, `array.jl:2812`;
#    - `_accumulate_promote_op`, `accumulate.jl:456` (`accumulate`, `cumsum`, `cumprod`);
#    - `promote_op`, `promotion.jl:641`, recorded with its caller (`reducedim.jl:1148`,
#      `slicearray.jl:47`, a program's own call, ...).
#    `grow_to!` (`array.jl:914,936`) needs no hook: it runs inside `collect` and `_collect`, which
#    record the result it returns.
# 2. **`Base._return_type` is rebound** to a wrapper that calls `Compiler.return_type` in the
#    caller's world, as before. Rebinding stops inference from folding the call, so every
#    consultation happens at run time and passes through the wrapper. A consultation that no hooked
#    site made is recorded with its frame: this is how a site missing from the list would show.
#
# A result counts only if a frame of the program's own code is below the site. If another hooked
# site comes first (`findall` calling `collect`), the inner result is that site's machinery and isn't
# counted. If neither does, the result belongs to Julia's start-up and isn't counted.
#
# The record's `entry` is the Base function the program called (`map`, `collect` for a
# comprehension, `materialize` for broadcast, `println` when `show` made the result, ...).

module RC06

const COUNTER_FILE = @__FILE__
const OUT = Ref{Union{Nothing,IOStream}}(nothing)
const PROGRAM = Ref{String}(get(ENV, "COUNT_PROGRAM", "?"))
const TOP_TESTSET = Ref{String}("")
const ENABLED = Ref(false)
const BUSY = Ref(false)
const ORIG = Base.Compiler.return_type
# Files that are the harness's, not the program's (the doctest driver sets this).
const HARNESS_FILES = Set{String}(split(get(ENV, "COUNT_HARNESS", ""), ':'; keepempty = false))
# The testset depth of a file's top level: 1 when the runner wraps the file in a testset.
const TEST_DEPTH = parse(Int, get(ENV, "COUNT_TEST_DEPTH", "0"))
const DEBUG = get(ENV, "COUNT_DEBUG", "") == "1"   # print each counted result's frames to stderr

function program_id()
    t = TOP_TESTSET[]
    isempty(t) && return PROGRAM[]
    Test = Base.loaded_modules[Base.PkgId(Base.UUID("8dfed614-e22c-5e08-85e1-65c5234f0b40"), "Test")]
    Base.invokelatest(Test.get_testset_depth) <= TEST_DEPTH ? PROGRAM[] * " | (top level)" : PROGRAM[] * " | " * t
end

# Base's and the stdlibs' frames carry bare file names ("array.jl") or paths under the install's
# `share/julia/`. Programs are files with absolute paths (a script, a test file; the doctest driver
# names each block `/doctest/PAGE/N`).
isbasefile(f::String) = !isabspath(f) || occursin("/share/julia/base/", f) ||
    occursin("/share/julia/stdlib/", f) || occursin("/share/julia/Compiler/", f) ||
    occursin("/share/julia/JuliaLowering/", f)
iscounter(fr) = String(fr.file) == COUNTER_FILE
# `@test ex` splices the program's `ex` into a frame filed under Test.jl: that frame is the program's.
isprogram(fr) = (f = String(fr.file);
    (!isbasefile(f) && f != COUNTER_FILE && !(f in HARNESS_FILES)) ||
    (fr.func === Symbol("macro expansion") && (endswith(f, "/Test.jl") || f == "Test.jl")))
loc(fr) = string(fr.func, " ", basename(String(fr.file)), ":", fr.line)

# A frame's function name without Julia's decorations (`#_accumulate_promote_op#kw_body#1065`).
fname(fr) = (p = split(string(fr.func), '#'; keepempty = false); isempty(p) ? "" : String(p[1]))

# Walk the frames below index `i` (the site's frame). Returns (:program, entry) when program code
# comes first, (:internal, site) when another hooked site does, (:startup, "") otherwise. Frames of
# the same site (a keyword method's body and its wrapper) are skipped.
istest(fr) = (f = String(fr.file); endswith(f, "/Test.jl") || f == "Test.jl")
function owner(st, i)
    j0 = i + 1
    while j0 <= length(st) && iscounter(st[j0]) && fname(st[j0]) == fname(st[i])
        j0 += 1
    end
    for j in j0:length(st)
        fr = st[j]
        iscounter(fr) && return (:internal, loc(fr))
        if isprogram(fr)
            if istest(fr)
                # `@test`'s own code running while the macro expands, not the program's expression
                k = j
                while k <= length(st) && istest(st[k]); k += 1; end
                k <= length(st) && occursin("macro_expansion.jl", String(st[k].file)) && return (:startup, "")
            end
            # the entry: the frame the program called, past Test's wrappers (`eval_test_function`)
            k = j - 1
            while k >= j0 && istest(st[k]); k -= 1; end
            return (:program, k < j0 ? fname(st[i]) : loc(st[k]))
        end
    end
    (:startup, "")
end

clean(s) = replace(s, '\t' => ' ', '\n' => ' ')

function emit(fields...)
    io = OUT[]
    io === nothing && return
    println(io, join(map(x -> clean(string(x)), fields), '\t'))
    flush(io)
end

# Called by each hooked site. `site` names it; `consulted` says whether it called `_return_type`;
# `empty` is `true`, `false` or `missing` (a type, not a collection); `T` is the element type, or
# the type a promote_op site returned.
function rec(site::String, consulted::Bool, empty, @nospecialize(T))
    (ENABLED[] && !BUSY[]) || return
    BUSY[] = true
    try
        st = stacktrace()
        i = findfirst(fr -> iscounter(fr) && fr.func !== :rec, st)
        i === nothing && return
        own, entry = owner(st, i)
        if site == "promote_op"
            # name it by its caller, the frame below promote_op
            j = findnext(fr -> !(iscounter(fr) && fname(fr) == "promote_op"), st, i + 1)
            site = j === nothing ? "promote_op" : "promote_op@" * loc(st[j])
            if j !== nothing && isprogram(st[j])
                site = "promote_op@program"
            end
        end
        own === :program || return
        if DEBUG
            println(stderr, "---- ", site, "  entry ", entry)
            foreach(fr -> println(stderr, "    ", loc(fr), "  ", fr.file), st[i:min(end, i + 14)])
        end
        emit("result", program_id(), site, consulted, empty === missing ? "-" : empty, T, entry)
    finally
        BUSY[] = false
    end
    nothing
end

# The wrapper `Base._return_type` is rebound to. It records only consultations no hooked site made.
function counting_return_type(@nospecialize(f), @nospecialize(t))
    if ENABLED[] && !BUSY[]
        BUSY[] = true
        try
            st = stacktrace()
            i = findfirst(fr -> fr.func === :counting_return_type, st)
            if i !== nothing
                j = findnext(fr -> fr.func !== Symbol("macro expansion"), st, i + 1)
                if j !== nothing && !iscounter(st[j])
                    own, entry = owner(st, j)
                    own === :program &&
                        emit("consult", program_id(), loc(st[j]), true, "-", f, entry)
                end
            end
        finally
            BUSY[] = false
        end
    end
    ORIG(f, t)
end

end # module RC06

# ---- the hooked sites: rc1's bodies, each with one `rec` call

Base.eval(quote
    const _return_type = $(RC06.counting_return_type)
end)

let rec = RC06.rec
Base.eval(quote
    # array.jl:834-852
    function collect(itr::Generator)
        isz = IteratorSize(itr.iter)
        et = @default_eltype(itr)
        if isa(isz, SizeUnknown)
            r = grow_to!(Vector{et}(), itr)
            $rec("collect(::Generator)", !(itr.f isa Type), isempty(r), eltype(r))
            return r
        else
            shp = _similar_shape(itr, isz)
            y = iterate(itr)
            if y === nothing
                r = _array_for_inner(et, isz, shp)
                $rec("collect(::Generator)", !(itr.f isa Type), true, eltype(r))
                return r
            end
            v1, st = y
            dest = _array_for_inner(typeof(v1), isz, shp)
            et′ = et <: Type ? Type : et
            RT = !(dest isa AbstractArray) ? Any :
                 isconcretetype(et′) ? AbstractArray{et′, ndims(dest)} : AbstractArray{<:et′, ndims(dest)}
            r = collect_to_with_first!(dest, v1, itr, st)::RT
            $rec("collect(::Generator)", !(itr.f isa Type), false, eltype(r))
            return r
        end
    end

    # array.jl:855-856
    function _collect(c, itr, ::EltypeUnknown, isz::SizeUnknown)
        r = grow_to!(_similar_for(c, @default_eltype(itr), itr, isz, nothing), itr)
        $rec("_collect", !(itr isa Generator && itr.f isa Type), isempty(r), eltype(r))
        r
    end

    # array.jl:858-872
    function _collect(c, itr, ::EltypeUnknown, isz::Union{HasLength,HasShape})
        et = @default_eltype(itr)
        shp = _similar_shape(itr, isz)
        y = iterate(itr)
        consulted = !(itr isa Generator && itr.f isa Type)
        if y === nothing
            r = _similar_for(c, et, itr, isz, shp)
            $rec("_collect", consulted, true, eltype(r))
            return r
        end
        v1, st = y
        dest = _similar_for(c, typeof(v1), itr, isz, shp)
        et′ = et <: Type ? Type : et
        RT = !(dest isa AbstractArray) ? Any :
             isconcretetype(et′) ? AbstractArray{et′, ndims(dest)} : AbstractArray{<:et′, ndims(dest)}
        r = collect_to_with_first!(dest, v1, itr, st)::RT
        $rec("_collect", consulted, false, eltype(r))
        r
    end

    # set.jl:61-65
    function _Set(itr, ::EltypeUnknown)
        T = @default_eltype(itr)
        consulted = !(itr isa Generator && itr.f isa Type)
        r = (isconcretetype(T) || T === Union{}) ? Set{T}(itr) : grow_to!(Set{T}(), itr)
        $rec("Set", consulted, isempty(r), eltype(r))
        return r
    end

    # set.jl:225-241
    function unique(itr)
        if isa(IteratorEltype(itr), HasEltype)
            T = eltype(itr)
            out = Vector{T}()
            seen = Set{T}()
            for x in itr
                !in!(x, seen) && push!(out, x)
            end
            return out
        end
        T = @default_eltype(itr)
        consulted = !(itr isa Generator && itr.f isa Type)
        y = iterate(itr)
        if y === nothing
            r = T[]
            $rec("unique", consulted, true, eltype(r))
            return r
        end
        x, i = y
        S = typeof(x)
        R = isconcretetype(T) ? T : S
        r = _unique_from(itr, R[x], Set{R}((x,)), i)
        $rec("unique", consulted, false, eltype(r))
        return r
    end

    # abstractdict.jl:644
    function dict_with_eltype(DT_apply::F, kv, t) where {F}
        r = grow_to!(dict_with_eltype(DT_apply, @default_eltype(typeof(kv))), kv)
        $rec("Dict", true, isempty(r), eltype(r))
        r
    end
    # abstractdict.jl:645-651
    function dict_with_eltype(DT_apply::F, kv::Generator, t) where F
        T = @default_eltype(kv)
        consulted = !(kv.f isa Type)
        r = if T <: Union{Pair, Tuple{Any, Any}} && isconcretetype(T)
            dict_with_eltype(DT_apply, kv, T)
        else
            grow_to!(dict_with_eltype(DT_apply, T), kv)
        end
        $rec("Dict", consulted, isempty(r), eltype(r))
        return r
    end

    # array.jl:2812-2815
    function findall(testf::Function, A)
        gen = (first(p) for p in pairs(A) if testf(last(p)))
        r = @default_eltype(gen) === Union{} ? collect(@default_eltype(keys(A)), gen) : collect(gen)
        $rec("findall", true, isempty(r), eltype(r))
        r
    end

    # promotion.jl:641-645
    function promote_op(f, S::Type...)
        argT = TupleOrBottom(S...)
        argT === Union{} && return Union{}
        r = _return_type(f, argT)
        $rec("promote_op", true, missing, r)
        return r
    end
end)

Base.eval(Base.Broadcast, quote
    # broadcast.jl:948-975
    @inline function copy(bc::Broadcasted)
        ElType = result_eltype(bc)
        if Base.isconcretetype(ElType)
            r = copyto!(similar(bc, ElType), bc)
            $rec("broadcast", true, isempty(r), eltype(r))
            return r
        end
        bc′ = preprocess(nothing, bc)
        iter = eachindex(bc′)
        y = iterate(iter)
        if y === nothing
            r = similar(bc′, ElType)
            $rec("broadcast", true, true, eltype(r))
            return r
        end
        I, state = y
        @inbounds val = bc′[I]
        dest = similar(bc′, typeof(val))
        @inbounds dest[I] = val
        ElType′ = ElType === Union{} ? Any : ElType <: Type ? Type : ElType
        RT = dest isa AbstractArray ? AbstractArray{<:ElType′, ndims(dest)} : Any
        r = copyto_nonleaf!(dest, bc′, iter, state, 1)::RT
        $rec("broadcast", true, false, r isa AbstractArray ? eltype(r) : typeof(r))
        return r
    end
end)

Base.eval(quote
    # accumulate.jl:456-491. The three promote_op calls inside are this site's machinery.
    function _accumulate_promote_op(op, v; init=nothing)
        function f(op, v, init)
            val = first(something(iterate(v)))
            return isnothing(init) ? Base.reduce_first(op, val) : op(init, val)
        end
        function g(op, v, r)
            local k
            for val in v
                k = op(r, val)
            end
            return k
        end
        function h(op, v, r)
            for val in v
                r = op(r, val)
            end
            return r
        end
        R = Base.promote_op(f, typeof(op), typeof(v), typeof(init))
        K = Base.promote_op(g, typeof(op), typeof(v), R)
        r = Base.promote_op(h, typeof(op), typeof(v), Base.promote_type(R, K))
        $rec("accumulate", true, missing, r)
        return r
    end
end)
end # let

# ---- Test's top-level testsets name the program (Test.jl:1538-1556 at rc1, plus one line)

function RC06_hook_test()
    Test = Base.loaded_modules[Base.PkgId(Base.UUID("8dfed614-e22c-5e08-85e1-65c5234f0b40"), "Test")]
    Core.eval(Test, quote
        function DefaultTestSet(desc::AbstractString;
                                verbose::Bool = something(Base.ScopedValues.get(VERBOSE_TESTSETS)),
                                showtiming::Bool = true,
                                failfast::Union{Nothing,Bool} = nothing,
                                source = nothing,
                                time_start::Float64 = time(),
                                rng = nothing,
                                )
            if get_testset_depth() == $(RC06.TEST_DEPTH)
                $(RC06.TOP_TESTSET)[] = string(source isa LineNumberNode ? source.line : "?", " ", desc)
                $(RC06.ENABLED)[] && $(RC06.emit)("program", $(RC06.PROGRAM)[] * " | " * $(RC06.TOP_TESTSET)[])
            end
            if isnothing(failfast)
                parent_ts = get_testset()
                if parent_ts isa DefaultTestSet
                    failfast = parent_ts.failfast
                else
                    failfast = global_fail_fast()
                end
            end
            return DefaultTestSet(String(desc)::String,
                verbose, showtiming, failfast, extract_file(source),
                time_start, rng, 0, 0., 0x00, ReentrantLock(), Any[])
        end
    end)
end

if get(ENV, "COUNT_TEST", "") == "1"
    using Test
    RC06_hook_test()
    RC06.TOP_TESTSET[] = "(top level)"
end

if haskey(ENV, "COUNT_OUT")
    RC06.OUT[] = open(ENV["COUNT_OUT"], "a")
    RC06.ENABLED[] = true
    # every program is listed, so that programs with no counted result are in the denominator
    RC06.emit("program", RC06.program_id())
end
