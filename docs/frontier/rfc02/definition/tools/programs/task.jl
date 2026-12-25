k() = (c = Channel{Int}(0); t = @task (for i in 1:3; put!(c, i * i); end; :done); bind(c, t); schedule(t); s = 0; for x in c; s += x; end; (s, istaskdone(t), fetch(t)))
