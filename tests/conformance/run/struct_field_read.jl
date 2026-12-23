# A struct's field read by name (#740; was among the programs Verne refused until layer 2c-2).
struct P
  a
end
println(P(1).a)
