# Draws 30 of the 42 entries of the pool as SET and the other 12 as SEALED, and writes
# set.jl + SET.md and sealed.jl + SEALED.md. The draw has a fixed seed; it is made once.
#
#     julia --startup-file=no split.jl
#
# It prints only the sizes, and not the names, so that the sealed entries stay unseen.

const SEED = 20261225
const HERE = @__DIR__

mutable struct SplitMix64
    state::UInt64
end

function next!(g::SplitMix64)
    g.state += 0x9e3779b97f4a7c15
    z = g.state
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end

function shuffled(names, seed)
    g = SplitMix64(seed)
    v = copy(names)
    for i in length(v):-1:2
        j = Int(next!(g) % UInt64(i)) + 1
        v[i], v[j] = v[j], v[i]
    end
    return v
end

# The text of `module Name ... end # Name`
function moduletext(text, name)
    first = findfirst("\nmodule $name\n", text)[1] + 1
    last = findfirst("\nend # $name\n", text)[end]
    return text[first:last]
end

function write_part(names, file, title, modname)
    pool = read(joinpath(HERE, "pool.jl"), String)
    open(joinpath(HERE, "$file.jl"), "w") do io
        println(io, "# $title: $(length(names)) of the 42 loops of pool.jl, drawn by split.jl with seed $SEED.")
        println(io, "# Written by split.jl; the form is that of pool.jl.\n")
        println(io, "module $modname\n")
        println(io, moduletext(pool, "Inputs"))
        for name in names
            println(io, moduletext(pool, name))
        end
        println(io, "const ENTRIES = Module[")
        for name in names
            println(io, "    ", name, ",")
        end
        println(io, "]\n\nend # $modname")
    end
    lines = readlines(joinpath(HERE, "POOL.md"))
    row(line) = match(r"^\| `(\w+)` \|", line)
    open(joinpath(HERE, "$(uppercase(file)).md"), "w") do io
        println(io, "# $title: $(length(names)) of the 42 loops of the pool\n")
        println(io, "Drawn by `split.jl` with seed $SEED; the loops are in `$file.jl`.")
        for line in lines[2:end]
            m = row(line)
            (m === nothing || m[1] in names) && println(io, line)
        end
    end
end

function main()
    pool = read(joinpath(HERE, "pool.jl"), String)
    names = [String(m[1]) for m in eachmatch(r"^module (\w+)$"m, pool)]
    filter!(name -> name != "LoopPool" && name != "Inputs", names)
    @assert length(names) == 42 == length(unique(names))
    drawn = shuffled(names, SEED)
    set, sealed = Set(drawn[1:30]), Set(drawn[31:42])
    write_part(filter(in(set), names), "set", "SET", "LoopSet")
    write_part(filter(in(sealed), names), "sealed", "SEALED", "LoopSealed")
    println("set: ", length(set), ", sealed: ", length(sealed))
end

main()
