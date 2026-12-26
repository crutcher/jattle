# Use the implementation's pre-start setter. Ordinary inheritance is the control.
using Base.ScopedValues
const level = ScopedValue(0)
function t002()
    a = @with level => 1 Task(() -> level[])
    b = @with level => 1 Task(() -> level[])
    b.scope = nothing
    (fetch(schedule(a)), fetch(schedule(b)), level[])
end
