module A end
module A; end
module A
end
module A
x
end
module A
    x
    y
end
module A x end
module A x; y end
baremodule A end
baremodule A
end
baremodule A
    x
end
module A
module B
end
end
module A
    module B
        x
    end
    module C
        y
    end
end
module A
    using B
    import C: d
    export f
    public g

    f() = 1
    g() = 2
end
module A
    baremodule B
    end
end
module A

end
module A # comment
end
module A
    "doc"
    f() = 1
end
module A
    const x = 1
    struct B end
end
module $A end
module A end; module B end
module var"A B" end
