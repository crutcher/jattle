include("run.jl"); include(joinpath(pwd(), "set/set.jl")); M = LoopSet.GenericLU
a = M.args(1); println(a); b = deepcopy(a); c = deepcopy(a); M.f(a...); println(a)
t = Run.translate(M.f, Base.typesof(a...); only=:order); println(length(t.loops), t.whys); r = t.f(b...); println(b, r); println(t.loops[1].args, " ", t.loops[1].prog.inputs, " ", typeof(t.loops[1].loop))
foreach(println, t.loops[1].prog.text[1:3]); println(t.loops[1].prog.consts)
