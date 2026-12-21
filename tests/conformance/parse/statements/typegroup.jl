typegroup
    struct A
        b::B
    end
    struct B
        a::Union{A, Nothing}
    end
end
typegroup end
typegroup
    "docs"
    mutable struct C end
    abstract type D end
end
typegroup = 1
