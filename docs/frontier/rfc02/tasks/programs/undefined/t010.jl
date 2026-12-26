# Test the public guard in a task. Never bypass it with Core.finalizer.
function t010()
    t = @async try
        finalizer(identity, 1)
        :accepted
    catch e
        e isa ErrorException ? :refused : :other
    end
    fetch(t)
end
