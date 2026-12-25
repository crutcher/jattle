# asks: integer - 2 2
# A broadcast into one of its own arguments: Base asks whether the other argument shares its memory (`dataids` of both).
function f()
    a = [1, 2, 3]; b = [4, 5, 6]
    a .= a .+ b
end
f()
