# Audit what Julia's own isequal does with two fresh results, without replacing anything.
function observe(f, args...)
    try
        f(args...)
    catch e
        e isa MethodError || rethrow()
        e.args
    end
end
for call in ((Base.raise_match_failure, :x, 2),
             (Base.Sort.make_scratch, nothing, String, 4),
             (Base.SyntaxContext, Base, (3,4)),
             (Base.expr_to_syntax, 1),
             (Base._RepeatInnerOuter.repeat_inner_outer, 1, 2, nothing))
    a, b = observe(call...), observe(call...)
    eq = try isequal(a,b) catch e; typeof(e) end
    println(first(call), " ", typeof(a), " identical ", a === b, " isequal ", eq)
end
