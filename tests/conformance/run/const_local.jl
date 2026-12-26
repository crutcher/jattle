# `const` of a local, here a `for` loop's, is a syntax error from lowering (#1867), after what runs before.
println(1)
for i in 1:2
    const z = i
end
