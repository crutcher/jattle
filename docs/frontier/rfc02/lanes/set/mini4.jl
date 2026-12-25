# Arrays that share memory, and one that doesn't start where its memory does. Giving up is a right answer; another result than Julia's isn't.
module LoopSet
flt(i) = 0.01 + mod(i * 0.6180339887498949, 1.0)
step!(r, a) = (for i in 2:length(a); r[i] = a[i-1] + 0.5 * a[i]; end; r)
module Apart; import ..step!, ..flt; const f = step!; args(n) = (zeros(n), [flt(i) for i in 1:n]); end
module Same;  import ..step!, ..flt; const f = step!; args(n) = (a = [flt(i) for i in 1:n]; (a, a)); end
module Shape  # the same memory under another shape
import ..flt
f(r, a) = (for i in 2:length(a); r[i] = a[i-1] + 0.5 * a[i]; end; r)
args(n) = (a = [flt(i) for i in 1:n]; (reshape(a, n, 1), a))
end
module ReadTwice  # two arrays that are only read may be one
import ..flt
f(r, a, b) = (for i in 2:length(a); r[i] = a[i-1] + b[i]; end; r)
args(n) = (a = [flt(i) for i in 1:n]; (zeros(n), a, a))
end
module Shifted; import ..step!, ..flt; const f = step!; args(n) = (a = [flt(i) for i in 0:n]; popfirst!(a); (zeros(n), a)); end
const ENTRIES = [Apart, Same, Shape, ReadTwice, Shifted]
end
