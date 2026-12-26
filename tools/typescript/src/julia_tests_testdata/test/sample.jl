# A test file in the shape of Julia's own, for julia_tests.test.ts.
using Random

double(x) = 2x
unused(x) = x

@testset "literals" begin
    @test 1 + 1 == 2
    @test_throws DivideError div(1, 0)
end

@testset "setup" begin
    a = 3
    b = 4
    v = [1]
    push!(v, a)
    @test a + 1 == b
    @test double(a) == 6
    @test length(v) == 2
end

@testset "loops" for T in (Int8, Int16)
    @test T(1) + T(1) == 2
end

for x in (1, 2)
    x == 2 && continue
    @test x == 1
end

let y = @inferred(identity(2))
    @test @inferred(double(y)) == 4
end

if true
    @test 1 < 2
else
    @test 1 > 2
end

@test 0.1 + 0.2 ≈ 0.3 atol=1e-12
@test 1 == 2 broken=true
@test randstring() isa String

function check(x)
    @test x > 0
end
