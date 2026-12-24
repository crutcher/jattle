# An undefined local called (#745): its `UndefVarError` comes before any argument is evaluated.
println(1)
let h
    h(println(2))
end
