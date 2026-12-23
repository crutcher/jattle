# Expansion is evaluation, pinned to one world per top-level statement.
macro shout(); println("expanding"); global made_at_expansion = 7; :(nothing); end
@shout
println(made_at_expansion)                    # a macro body printed and defined a global
macro boom(); error("thrown at expansion"); end
try; eval(:(@boom)); catch e; println(typeof(e), ": ", sprint(showerror, e)[1:min(end, 60)]); end
# A method a macro body defines is not visible to a later macro call in the same statement.
macro defh(); Core.eval(__module__, :(h() = 42)); :(nothing); end
macro useh(); :($(h())); end
try
    eval(quote
        @defh
        @useh
    end)
catch e
    println("same statement: ", typeof(e), " ", sprint(showerror, e)[1:min(end, 80)])
end
eval(:(@useh)) |> x -> println("next statement: ", x)
