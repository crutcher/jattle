# Ask rc1 which method would run. Never execute a candidate here.
const sites = Dict{Tuple{String,Int},Vector{Method}}()
Base.visit(Core.methodtable) do m
    push!(get!(Vector{Method}, sites, (String(m.file),Int(m.line))),m)
end

# Each row gives the spelling to feed the image and its value for dispatch.
const pool = Tuple{String,Any}[]
function inputs(exprs)
    for s in exprs
        push!(pool, (s, Core.eval(Main, Meta.parse(s))))
    end
end
inputs(["1","2","0","-3","7","4","19","-1", "true","false",
        "2.5","-1.0","0.0","0.125","1.0", "1:3","3:5","2:1","1:2:7","0:2:4","7:-1:4",
        "(1,2)","(3,4)","(5,6)","()","(2,)","(-1,)","(0,)","(1,2,3)","(5,6,4)","(4,3,2)",
        "'a'","'β'","'0'","' '","'Z'","'猫'","'\\n'","'😀'",
        "\"abc\"","\"aβ\"","\"\"","\" x y \"","\"123\"","\"😀猫\"","\"z\"",
        ":x",":y",":abc","nothing","missing","1//2","-3//2","2//3","1+2im","3-2im","0+0im",
        "1.0+2.0im","0.0+0.0im","-1.0+0.0im","1=>2","2=>3","3=>1",
        "Base.OneTo(2)","Base.OneTo(0)","Base.OneTo(4)",
        "CartesianIndex(1,2)","CartesianIndex(2,3)","CartesianIndex(3,4)",
        "SubString(\"abcd\",1,2)","SubString(\"xyz\",2,3)","SubString(\"aβ\",2,2)",
        "Base.identity","Base.abs","Base.isodd","Base.:(+)","Base.:(-)","Base.:(*)",
        "Int","UInt8","Float64","Bool","String","Char","Nothing","Any","Integer","Real","Number",
        "RoundDown","RoundUp","RoundNearest","RoundToZero","Base","Core","Main",
        "Val(1)","Val(2)","Val(3)","Val(true)","Val(false)","Base.Colon()"])
for t in ["UInt","Int8","UInt8","Int16","UInt16","Int32","UInt32","Int128","UInt128","Float32","Float16"]
    inputs(["$t($i)" for i in (startswith(t,"U") ? [1,2,0,7,63] : [1,2,0,-3,7])])
    inputs([t])
end

inputs(["Base.OneTo(1)", "Base.Slice(1:2)", "Base.Slice(3:4)", "Base.Slice(2:1)",
        "CartesianIndices((1:2,))", "CartesianIndices((2:4,))", "CartesianIndices((1:0,))",
        "LinearIndices((1:3,))", "LinearIndices((1:2,))", "LinearIndices((1:1,))",
        "Base.IndexLinear()", "Base.IndexCartesian()", "Base.HasLength()", "Base.SizeUnknown()",
        "Core.svec(1)", "Core.svec(1,2)", "Core.svec()", "v\"1.0\"", "v\"2.1\"", "v\"0.9\"",
        "(a=1,)", "(b=2,)", "(a=3,b=4)", "Base.Fix1(+,1)", "Base.Fix1(+,2)", "Base.Fix1(+,3)",
        "Vector{Int}", "Vector{Float64}", "Vector{Bool}", "Tuple{Int}", "Tuple{Float64}", "Tuple{}",
        "Base.Order.Forward","Base.Order.Reverse","π","Base.MathConstants.e","Base.MathConstants.γ",
        "Base.Iterators.reverse(1:3)", "Base.Iterators.reverse(3:4)", "Base.Iterators.reverse(2:1)"])
const outputs = [("stdout",stdout), ("devnull",devnull)]
const exceptions = [(s, Core.eval(Main,Meta.parse(s))) for name in ("ErrorException","ArgumentError","KeyError","AssertionError","OverflowError","DimensionMismatch")
                    for s in ("$name(\"a\")","$name(\"β\")","$name(\"\")")]
# Literal-only subcalls of examples and conformance programs. Treat syntax as data.
const examples = IdDict{Method,Vector{Tuple{String,Vector{String}}}}()
function collect_calls(ex, source)
    ex isa Expr || return
    if ex.head == :call && length(ex.args) > 1 && ex.args[1] isa Symbol && isdefined(Base, ex.args[1])
        args = ex.args[2:end]
        if all(x -> x isa Union{Int,UInt8,UInt16,UInt32,UInt64,Bool,Char,String,Float64} &&
                    (!(x isa Number) || abs(big(x)) <= 100) && (!(x isa String) || sizeof(x) <= 32),args)
            f = getfield(Base,ex.args[1])
            m = try which(f, Base.typesof(args...)) catch; nothing end
            if m isa Method
                push!(get!(Vector{Tuple{String,Vector{String}}},examples,m), (source,repr.(args)))
            end
        end
    end
    for a in ex.args
        collect_calls(a,source)
    end
end
for (dir, _, files) in walkdir(ARGS[2]), file in files
    endswith(file,".jl") || continue
    path = joinpath(dir,file)
    for (line,s) in enumerate(eachline(path))
        prompt = match(r"^\s*julia> (.+)",s)
        isnothing(prompt) && continue
        # The prompt is inside a docstring. Only single-line literal calls count.
        text = replace(prompt[1], "\\\\" => "\\", "\\\$" => "\$", "\\\"" => "\"")
        ex = try Meta.parse(text;raise=false) catch; nothing end
        collect_calls(ex, "doc/"*relpath(path,ARGS[2])*":"*string(line))
    end
end
for folder in ["run","unsupported"], file in sort(readdir("tests/conformance/"*folder))
    endswith(file,".jl") || continue
    collect_calls(Meta.parseall(read("tests/conformance/$folder/$file",String)), "test/$folder/$file")
end

function matches(@nospecialize(f), m, args)
    try
        which(f, Base.typesof(args...)) === m
    catch
        false
    end
end

function probes(@nospecialize(f), m)
    calls = String[]
    used = Any[]
    function add(source, spellings, args)
        any(x -> x === args, used) && return
        push!(used,args)
        push!(calls,source*"|"*join(spellings,","))
    end
    for kind in ("doc/","test/")
        for (src, spelling) in get(examples,m,[])
            startswith(src,kind) || continue
            args = Tuple(Core.eval(Main,Meta.parse(s)) for s in spelling)
            matches(f,m,args) && add(src,spelling,args)
            break
        end
    end
    pars = Base.unwrap_unionall(m.sig).parameters
    n = length(pars) - 1
    if m.isva || n > 4 || n == 0
        return calls
    end
    choices = [filter(p -> isa(p[2], t),
                      t <: IO ? outputs : t <: Exception ? exceptions : pool) for t in pars[2:end]]
    any(isempty, choices) && return calls
    # Cycle the arguments together, then try combinations of different types.
    seen = Set{Tuple}()
    for k in 0:1600
        indexes = ntuple(i -> 1 + mod(k < 200 ? k + i - 1 : div(k-200,11^(i-1)),length(choices[i])),n)
        indexes in seen && continue
        push!(seen,indexes)
        xs = [choices[i][indexes[i]] for i in 1:n]
        args = Tuple(x[2] for x in xs)
        matches(f,m,args) && add("type",first.(xs),args)
        length(calls) >= 5 && break
    end
    calls
end
function plan()
    for row in eachline(ARGS[1])
        id, file, lo, hi, name = split(row,'\t')
        for line in parse(Int,lo):parse(Int,hi), m in get(sites,(file,line),Method[])
            string(m.name) == name || continue
            mod = string(m.module)
            (mod == "Base" || mod == "Core" || startswith(mod,"Base.")) || continue
            isdefined(m.module,m.name) || continue
            f = getfield(m.module,m.name)
            calls = probes(f,m)
            println(join((id,file,line,mod,name,m.sig,calls...),'\t'))
        end
    end
end
plan()
