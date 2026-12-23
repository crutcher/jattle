# How many worlds each kind of top-level statement makes.
W() = Int(Base.get_world_counter())
const w0 = Ref(0)
m() = (w0[] = W(); nothing)
d(what) = println(rpad(what, 58), " world +", W() - w0[])
m(); d("(empty)")
m()
const a = 1
d("const a = 1 (first)")
m()
const a = 1
d("const a = 1 (egal again)")
m()
const a = 2
d("const a = 2 (different)")
m()
Core.declare_const(Main, :a, 3)
d("Core.declare_const(Main, :a, 3)")
m()
Core.declare_const(Main, :a, 3)
d("Core.declare_const again, egal")
m()
Core.declare_const(Main, :u)
d("Core.declare_const(Main, :u) (no value)")
m()
const u = 5
d("const u = 5 after const u")
m()
global g1
d("global g1")
m()
global g1
d("global g1 again")
m()
g1 = 1
d("g1 = 1 after global g1")
m()
g1 = 2
d("g1 = 2 (second assignment)")
m()
global g1
d("global g1 after assignment")
m()
g2 = 1
d("g2 = 1 (undefined before)")
m()
global g3::Int
d("global g3::Int")
m()
global g3::Int
d("global g3::Int again")
m()
g3 = 1
d("g3 = 1")
m()
global g4::Int = 1
d("global g4::Int = 1")
m()
f1() = 1
d("f1() = 1 (new function)")
m()
f1() = 2
d("f1() = 2 (redefined method)")
m()
f1(x) = 2
d("f1(x) = 2 (new method)")
m()
function f2 end
d("function f2 end")
m()
function f2 end
d("function f2 end again")
m()
f3(x=1) = x
d("f3(x=1) = x (default arg: 2 methods)")
m()
f4(; k=1) = k
d("f4(; k=1) = k (keyword sorter)")
m()
macro mm() 1 end
d("macro mm() 1 end")
m()
h1 = x -> x
d("h1 = x -> x")
m()
struct S1; x::Int; end
d("struct S1 (first)")
m()
struct S1; x::Int; end
d("struct S1 (same layout again)")
m()
struct S1; x::Int; y::Int; end
d("struct S1 (different layout)")
m()
struct S2; x; end
d("struct S2; x::Any (first)")
m()
abstract type A1 end
d("abstract type A1 (first)")
m()
abstract type A1 end
d("abstract type A1 (again)")
m()
abstract type A1 <: Real end
d("abstract type A1 <: Real (different)")
m()
primitive type P1 8 end
d("primitive type P1 8 (first)")
m()
primitive type P1 8 end
d("primitive type P1 8 (again)")
m()
begin
    local y = 1
    y += 1
end
d("a block of locals")
m()
f1(1.0)
d("a call")
m()
import Base.Meta
d("import Base.Meta")
m()
import Base.Meta
d("import Base.Meta again")
m()
module M1; export e1; const e1 = 1; end
d("module M1; export e1; const e1 = 1; end")
m()
using .M1
d("using .M1")
m()
using .M1
d("using .M1 again")
