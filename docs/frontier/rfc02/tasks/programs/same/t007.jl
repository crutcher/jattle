# A finite control for a catchable depth limit. No native stack exhaustion.
function t007()
    f(n) = n == 0 ? throw(StackOverflowError()) : 1 + f(n-1)
    try
        f(3)
    catch e
        e isa StackOverflowError ? 42 : 0
    end
end
