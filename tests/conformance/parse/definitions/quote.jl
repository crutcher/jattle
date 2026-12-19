quote end
quote
end
quote a end
quote a; b end
quote
    a
end
quote
    a
    b
end
quote; a; end
:a
:A
:_
:a1
:(a)
:(a + b)
:(a, b)
:(a; b)
:(a = 1)
:(a...)
:(f(x))
:(a.b)
:(a[1])
:(a -> b)
:(a ? b : c)
:(a::T)
:(begin a end)
:(function f end)
:(f(x) = 1)
:()
:(;)
:+
:-
:*
:/
:^
:(+)
:(=)
:(==)
:<
:<=
:!
:~
:(:)
:(::)
:.
:(.)
:..
:...
:.+
:.==
:&&
:||
:->
:<:
:+=
:.=
:$
:if
:else
:end
:for
:function
:begin
:quote
:true
:false
:in
:isa
:where
:struct
:outer
:var"a b"
:"s"
:("s")
:'c'
:1
:1.0
:[a, b]
:[a b]
:{a, b}
:(:a)
:(:(a))
:(:(:a))
:(a + $b)
:($a)
:($a + $b)
:($(a))
:($(a + b))
:($(a...))
:(f($a))
:(f($(a...)))
:(f($a...))
:($f(x))
:($a = 1)
:($a.b)
:(a.$b)
:(a.$(b))
:($(a).b)
:($a[1])
:("$a")
:("$($a)")
:($(a), $(b))
:(:($$a))
:(:($a))
:($:a)
:($(:a))
quote
    $a
end
quote
    $a = 1
    $(b...)
end
quote
    f($x) = $y
end
quote
    quote
        $$a
    end
end
$a
$(a)
$a + b
$(a + b)
f($a)
$a.b
$f(x)
$$a
$a...
$(a...)
x = :y
x = :(y)
f(:a, :b)
:a => 1
:a => :b
(:a, :b)
[:a, :b]
a ? :b : :c
a ? b : :c
:a == :b
:a.b
:a[1]
:a(b)
:(a)(b)
:a'
:a + b
:a:b
a::b
a:::b
::a
quote
    a
end |> f
x = quote
    a
end
f(quote a end)
:(1 + $(esc(x)))
Expr(:call, :+, 1, 2)
QuoteNode(:a)
