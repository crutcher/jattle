# `:s > "a"` reports `isless("a", :s)`, its arguments swapped (#1682).
println(1)
println(:s > "a")
