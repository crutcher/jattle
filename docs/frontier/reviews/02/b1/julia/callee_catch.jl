# A throw in a callee's catch block, caught in its caller, whose block then throws too: three exceptions.
h() = try; div(1, 0); catch; undefined_name; end
try; h(); catch; println(length(current_exceptions())); println(6); end
println(length(current_exceptions()))
try; h(); catch; div(1, 0); end
