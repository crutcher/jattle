@m
@m a
@m a b
@m a b c
@m()
@m(a)
@m(a, b)
@m(a, b, c)
@m(a; b)
@m(a; b = 1)
@m(a, b = 1)
@m(a...)
@m a, b
@m a + b
@m a = b
@m a b = c
@m a => b
@m a ? b : c
@m a -> b
@m a && b
@m -a
@m - a
@m a - b
@m a -b
@m a...
@m (a, b)
@m (a)
@m ()
@m [a, b]
@m [a b]
@m[a, b]
@m[a b]
@m[a for a in b]
@m {a, b}
@m{a, b}
@m "s"
@m "s" a
@m 1 2.0 'c' :d
@m begin
    a
end
@m begin a end b
@m function f end
@m f(x) = 1
@m struct A end
@m if a b end
@m for i in x a end
@m let x = 1
    x
end
@m quote a end
@m f() do x
    x
end
@m1 @m2 a
@m1 @m2 a b
@m1 a @m2 b
@m1(@m2(a))
@m1(@m2 a)
@m1(@m2 a, b)
A.@m
A.@m a
A.@m(a)
A.B.@m a
@A.m
@A.m a
@A.m(a)
@A.B.m a
A.B.@m
@.
@. a + b
@. a = b * c
A.@. a
@m.a
@m.a b
@m(a).b
@m(a)[1]
@m(a) + b
@m(a)(b)
@m a b; c
@m; a
x = @m
x = @m a
x = @m a b
x = @m(a) + 1
f(@m)
f(@m a)
f(@m a b)
f(@m(a), b)
f(@m a, b)
f(a, @m b)
[@m a b]
[@m(a) b]
[@m a, b]
(@m a b)
(@m a, b)
(@m a; b)
@m x y...
@m x::T
@m x = 1 y = 2
@m a.b
@m a[1]
@m a(b)
@m a'
@m 'a'
@m :a
@m :(a + b)
@m $a
@m @n
@m(@n)
@var"m" a
@var"a b" c
@m!
@m! a
@m_n a
@M a
@m a #= comment =# b
@m a # comment
@m(
    a,
    b,
)
@m a begin
    b
end
@m(a) do x
    x
end
@m a.b c[1] d(e)
@m a (b)
@m a [b]
@m a ? b : c d
@m a where T
@m A{T} where T
@m f(x)::T
@m x y z
@doc "s" f
@m return a
@m const x = 1
@m global x
@m import A
@m export a
@m
a
@m a,
    b
@m a +
    b
@m(a)'
@m a'
-@m a
!@m(a)
a[@m end]
a[@m(end)]
@end
@if a
@true a
@in a
@isa a
@where a
