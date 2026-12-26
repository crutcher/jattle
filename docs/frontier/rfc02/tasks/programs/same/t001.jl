# The old exception must survive while a different task handles its own.
function t001()
    t = @async try
        throw(Ref(41))
    catch
        yield()
        rethrow()
    end
    try
        throw(:parent)
    catch e
        yield()
        parked = istaskstarted(t) && !istaskdone(t)
        try
            wait(t)
        catch outer
            return (parked, outer isa TaskFailedException, t.result[] + 1, e === :parent)
        end
    end
end
