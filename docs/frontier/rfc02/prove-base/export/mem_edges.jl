# Writes antt/src/MemEdges.antt: closed runs over a heap of reverse! and searchsortedfirst, and what rc1 itself made of the same
# memory. julia -O1 --startup-file=no mem_edges.jl. The vectors fill their memory, or end early in it, or start late (push!, pop!, popfirst!)
const W="add ashr band below_zero bor bxor cut differ digits flip flipsign lshr mag mul mul_leaves neg ones quot quot_leaves rem same_word shl sle slt sub ult up widen word low_zeros"
b(x)=string(reinterpret(UInt64,x)); list(xs)=isempty(xs) ? "[]" : "[ "*join(b.(xs),", ")*" ]"
heap(v)=(m=v.ref.mem; "[ vector_from 7 2 $(Core.memoryrefoffset(v.ref)) $(length(v)), record { type = 8; cells = words $(list(collect(m))) } ]")
function shapes(xs)          # the same elements in three memories. The words that nobody uses are set, so that the file is always the same
    a=copy(xs); c=copy(xs); push!(c,0); pop!(c); for i in length(c)+1:length(c.ref.mem); c.ref.mem[i]=70+i; end
    d=vcat([-9,8],xs); popfirst!(d); popfirst!(d); (a,c,d)
end
o=String[]; n=0
claim(a,b)=(global n+=1; push!(o,"r$n : hsteps image $a ≡ $b\nunfolding $W\nr$n = refl"))
for k in 0:7, v in shapes([(5i+3)%17-4 for i in 0:k-1])
    h=heap(v); r=reverse!(v); r===v || error("not itself"); claim("1800 ($h, start image [ reverse_fn, own 20 1 ])","($(heap(v)), done (own 20 1))")
end
for k in 0:6, (j,v) in enumerate(shapes(sort([(5i+3)%11-4 for i in 0:k-1]))), x in -5:(j==1 ? 2 : 4):8
    h=heap(v); r=searchsortedfirst(v,x); claim("900 ($h, start image [ searchsortedfirst_fn, own 20 1, int 0 $(b(x)) ])","($(heap(v)), done (int 0 $r))")
end
open(joinpath(@__DIR__,"../antt/src/MemEdges.antt"),"w") do io
    println(io,"-- Written by export/mem_edges.jl: closed runs over a heap, with the memory and the answer that rc1 itself left\nfrom Prim.Native.Nat use ℕ\nfrom std.List use [], ◌∷◌\nfrom std.Path use refl, ◌≡◌\nfrom base.Heap use Heap, hsteps\nfrom base.Kernel use State, done, int, own, start\nfrom base.MemImage use image, reverse_fn, searchsortedfirst_fn\nfrom base.MemStatements use vector_from, words\nfrom base.Words use ",replace(W," "=>", "),"\n")
    foreach(x->println(io,x),o)
end
println(n," runs")
