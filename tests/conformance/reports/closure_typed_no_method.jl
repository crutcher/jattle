# A closure a function returns, called with an argument its typed parameter doesn't take (#1661): the
# candidate marks the parameter `!Matched`, and the type is named after the function it is made in
# (`adder`; `mk`'s closure, never made, takes a name of its own function's).
function mk(n)
  (y::Int) -> y + n
end
function adder()
  (y::Int) -> y * 2
end
h = adder()
println(h(4))
h(1.5)
