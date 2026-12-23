p(x)=println(x)
p([x for x in [1,2] if x>5])
p([x>0 ? 1 : 2.0 for x in [1,2] if x>5])
f(x::Int)=1; f(x::Float64)=2; f(x::Bool)=3
h(x)=f(Any[x][1])
p(map(h, Int[]))
f(x::String)=4
p(map(h, Int[]))
k(x::Int8)=1; k(x::Int16)=1; k(x::Int32)=1; 
m(x)=k(Any[x][1])
p(map(m, Int[]))
k(x::Int64)=1
p(map(m, Int[]))
w(x)= x>0 ? (x,) : (x,x)
p(map(w, Int[]))
nest(x,n)= n==0 ? x : nest((x,),n-1)
p(map(x->nest(x,3), Int[]))
s(x,n)= n==0 ? x : s(x/2,n-1)
p(map(x->s(x,3), Int[]))
p(Int[] .|> (x->x>0 ? nothing : x))
p(collect(x for x in Any[]))
p([length(string(x)) for x in Int[]])
