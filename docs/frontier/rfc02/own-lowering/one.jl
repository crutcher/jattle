ccall(:verne_include, Any, (Any, Any, Any), Base, "negate(x) = -x",
      ("int.jl", (Base.negate, 7), (Base.negate, 0), (Base.negate, -19)))
