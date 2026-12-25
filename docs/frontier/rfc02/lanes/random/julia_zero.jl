# Two of 57,698 random loops "differed" because Julia 1.14.0-rc1 is wrong here: the sign of a zero. Run it with and without -O0.
f(x) = 0.0 * min(0.0 - x, 1.0)
g(x) = max(0.0, 0.0 + x) * 0.0
println(VERSION, " ", Sys.ARCH, " -O", Base.JLOptions().opt_level, ": f(0.0) = ", Base.invokelatest(f, 0.0), " and g(-0.0) = ", Base.invokelatest(g, -0.0), "; right is 0.0 for both")
