function f(x); if @generated; :("gen"); else; "fallback"; end; end
println(f(1))
println(invokelatest(f, 1.0))
