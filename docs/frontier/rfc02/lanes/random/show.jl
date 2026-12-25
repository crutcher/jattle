# show.jl GENERATOR SEED: a random loop and its program.
const GEN = ARGS[1]; const SEED_ = parse(Int, ARGS[2]); empty!(ARGS); push!(ARGS, GEN, "none"); include("rnd.jl")
src, mk = randomloop(SEED_); f = Core.eval(Main, Meta.parse("let; " * src * "; end")); t = Run.translate(f, Base.typesof(mk(8, 0)...)); println(src)
for d in t.loops; d === nothing && continue; println("lanes ", d.loop.lanes); for (k, l) in enumerate(d.loop.prog.text); println(k - 1, ": ", l); end; end
