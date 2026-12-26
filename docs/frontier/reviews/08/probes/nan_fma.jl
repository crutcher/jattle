# NaN payloads through fma and muladd with several NaN operands.
n1 = reinterpret(Float64, 0x7ff8000000000001); n2 = reinterpret(Float64, 0x7ff8000000000002); n3 = reinterpret(Float64, 0x7ff8000000000003)
b(x) = string(reinterpret(UInt64, x), base=16)
f(a, b, c) = fma(a, b, c); g(a, b, c) = muladd(a, b, c); h(a,b) = a + b; k(a,b) = a*b
A = Base.inferencebarrier
println("fma(n1,n2,n3) ", b(f(A(n1), A(n2), A(n3))), "  fma(1,n2,n3) ", b(f(A(1.0), A(n2), A(n3))), "  fma(n1,1,n3) ", b(f(A(n1), A(1.0), A(n3))))
println("muladd(n1,n2,n3) ", b(g(A(n1), A(n2), A(n3))), "  n1+n2 ", b(h(A(n1), A(n2))), "  n2+n1 ", b(h(A(n2), A(n1))), "  n1*n2 ", b(k(A(n1), A(n2))))
