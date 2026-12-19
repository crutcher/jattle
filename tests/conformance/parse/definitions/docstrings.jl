"doc"
f() = 1
"doc"
function f end
"doc"
function f(x)
    x
end
"""
doc
"""
f(x) = x
"""
    f(x)

doc
"""
function f(x) end
"""doc"""
f
"doc"
struct A end
"doc"
mutable struct A
    x
end
"doc"
abstract type A end
"doc"
primitive type A 8 end
"doc"
module A end
"doc"
macro m() end
"doc"
const x = 1
"doc"
x = 1
"doc"
x
"doc"
f(x)
"doc"
A.f
"doc"
@m a
"doc"
global x
"doc $a"
f
"doc" f
"doc" f() = 1
"doc" function f end
"""doc""" f
"not a doc"

f
"not a doc"; f
"not a doc" # comment

f
"not a doc"
# comment
f
"doc" # comment
f
"doc"
"another"
f
"doc"
:a
"doc"
1
"doc"
(a, b)
"doc"
a, b
"doc"
a + b
"doc"
begin a end
"doc"
quote a end
"doc"
f(x) do y end
"doc"
x -> y
"doc"
r"a"
r"not a doc"
f
`not a doc`
f
"doc"
f, g
@doc "doc" f
@doc "doc"
f
@doc """
doc
""" f
@doc "doc" function f end
@doc raw"doc" f
@doc doc"doc" f
module A
"doc"
f() = 1
"doc"
g
end
module A
"not a doc"
end
begin
    "doc"
    f
end
function f()
    "not a doc"
    g
end
let
    "not a doc"
    f
end
if a
    "not a doc"
    f
end
quote
    "doc"
    f
end
("not a doc"; f)
"doc"
f; g
"doc"
f = "value"
"alone at the end"
