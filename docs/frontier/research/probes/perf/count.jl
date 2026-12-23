function collatz(n); steps = 0; while n != 1; n = n % 2 == 0 ? n ÷ 2 : 3n + 1; steps += 1; end; steps; end
function inner(i, m); s = 0; j = 0; while j < m; j += 1; s += (i*j) % 7; end; s; end
fib(n) = n < 2 ? n : fib(n-1) + fib(n-2)
for (f,t) in ((collatz,(Int,)),(inner,(Int,Int)),(fib,(Int,))); println(only(code_lowered(f,t))); end
