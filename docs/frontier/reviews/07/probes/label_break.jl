# Verne's #937: a `break` out of a labelled block skips an assignment that a closure is taken to have seen.
function k()
    out = []
    for i in 1:3
        local x
        @label L begin
            i == 2 && break L
            x = i
        end
        push!(out, () -> @isdefined(x) ? x : 0)
    end
    [p() for p in out]
end
println("#937: ", k())
