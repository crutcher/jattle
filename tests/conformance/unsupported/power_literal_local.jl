# As it is after `global`, in one declaration (#940).
# Lifted by: #940
x = 2
let
    global x ^= -1
end
println(x)
