# `<` of two nothings (#1675): Julia reports `isless`, and no method of `isless` takes `nothing` but as `Any`.
println(nothing < nothing)
