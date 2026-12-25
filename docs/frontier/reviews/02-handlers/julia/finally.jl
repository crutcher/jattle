g() = try; println(1); div(1, 0); finally; println(2); end
try; g(); catch; println(3); end
