m(a::Int,b::Int,c::Int) = 1
m(a::Int,b::Int,c::Float64) = 1
m(a::Int,b::Int,c::Bool) = 1
m(a::Int,b::Float64,c::Int) = 1
m(a::Int,b::Float64,c::Float64) = 1
m(a::Int,b::Float64,c::Bool) = 1
m(a::Int,b::Bool,c::Int) = 1
m(a::Int,b::Bool,c::Float64) = 1
m(a::Int,b::Bool,c::Bool) = 1
m(a::Float64,b::Int,c::Int) = 1
m(a::Float64,b::Int,c::Float64) = 1
m(a::Float64,b::Int,c::Bool) = 1
m(a::Float64,b::Float64,c::Int) = 1
m(a::Float64,b::Float64,c::Float64) = 1
m(a::Float64,b::Float64,c::Bool) = 1
m(a::Float64,b::Bool,c::Int) = 1
m(a::Float64,b::Bool,c::Float64) = 1
m(a::Float64,b::Bool,c::Bool) = 1
m(a::Bool,b::Int,c::Int) = 1
m(a::Bool,b::Int,c::Float64) = 1
m(a::Bool,b::Int,c::Bool) = 1
m(a::Bool,b::Float64,c::Int) = 1
m(a::Bool,b::Float64,c::Float64) = 1
m(a::Bool,b::Float64,c::Bool) = 1
m(a::Bool,b::Bool,c::Int) = 1
m(a::Bool,b::Bool,c::Float64) = 1
m(a::Bool,b::Bool,c::Bool) = 1
function f(n)
 s=0
 i=0
 while i<n
  i+=1
  s+=m(1,1,1)
 end
 s
end
println(f(10000))
