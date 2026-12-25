function inner(i, m); s = 0; j = 0; while j < m; j += 1; s += (i*j) % 7; end; s; end
function outer(n, m); t = 0; for i in 1:n; t += inner(i, m); end; t; end
fib(n) = n < 2 ? n : fib(n-1) + fib(n-2)
function collatz(n); steps = 0; while n != 1; n = n % 2 == 0 ? n ÷ 2 : 3n + 1; steps += 1; end; steps; end
function total(n); t = 0; for i in 1:n; t += collatz(i); end; t; end
g(x::Int) = x + 1; g(x::Float64) = 2; g(x::Bool) = 3
function f(n); s = 0; i = 0; while i < n; i += 1; s += g(i) + g(1.5) + g(true); end; s; end
outer(1,1); fib(2); total(2); f(2)
const R = Ref.((40000, 32, 10^6, 10^8))
for (nm, th) in ("nested 4e7" => () -> outer(R[1][], 1000), "fib 32" => () -> fib(R[2][]), "collatz 1e6" => () -> total(R[3][]), "disp 1e8" => () -> f(R[4][]))
    t = @elapsed r = th()
    println(nm, " ", t, " ", r)
end
