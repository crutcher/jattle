# A method defined in the `try` can't be called in its catch block, which runs in the world of the `enter`.
try; global w() = 1; div(1, 0); catch; println(try; w(); catch e; typeof(e); end); end
begin; try; global v() = 1; catch; end; println(v()); end
