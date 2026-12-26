# The probes exercise allocation, moving to the front and using a spare cell.
t001() = push!([1], 2)[2]
t002() = push!(Int[], 3)[1]
t003() = (a = [1,2,3,4,5,6]; Base._deletebeg!(a, 4); push!(a, 7)[3])
t004() = (a = [1,2,3]; pop!(a); push!(a, 4)[3])

function squares(n::Int)
    v = Int[]
    for i in 1:n
        push!(v, i*i)
    end
    return v
end
t005() = squares(4)[3]
t006() = length(squares(0))
t007() = try pop!(Int[]) catch; 1 end
t008() = append!([1,2], [3,4])[4]
t009() = length(append!(Int[], Int[]))
t010() = (a = [1,2,3,4]; pop!(a); append!(a, [7])[4])
t011() = length(resize!([3,4], 1))
t012() = length(resize!([3,4], 9))
t013() = length(resize!([3,4], 2))
t014() = try resize!(Int[], -1) catch; 1 end

#= flatten
{"function":"_growend!", "types":["Vector{Int}", "Int"], "module":"GrowEnd", "source":"array.jl", "line":1212, "proof":"grow"}
=#

#= flatten
{"function":"push!", "types":["Vector{Int}", "Int"], "module":"Push", "source":"array.jl", "line":1353, "proof":"push"}
=#

#= flatten
{"function":"pop!", "types":["Vector{Int}"], "module":"Pop", "source":"array.jl", "line":1721, "proof":"pop"}
=#

# After k iterations v holds prefix k. Multiplication wraps at 64 bits.
#= flatten
{"function":"squares", "types":["Int"], "module":"Squares", "proof":"builder"}
abbrev pub prefix : ℕ → List ℕ
prefix zero = []
prefix (suc k) = join (prefix k) [ suc k * suc k % 2 ^ 64 ]
=#

#= flatten
{"function":"resize!", "types":["Vector{Int}", "Int"], "module":"Resize", "source":"array.jl", "line":1585, "proof":"resize"}
=#

#= flatten
{"function":"append!", "types":["Vector{Int}", "Vector{Int}"], "module":"AppendMany", "source":"array.jl", "line":1422, "proof":"append"}
=#

filtered(a::Vector{Int}) = filter(iseven, a)
t015() = filtered([1,2,3,4])[2]
t016() = length(filtered([1,3]))
t017() = length(filtered(Int[]))
t018() = filtered([2,4])[1]

#= flatten
{"function":"filtered", "types":["Vector{Int}"], "module":"Filtered", "proof":"filter"}
=#

t019() = try Base.Checked.checked_add(typemax(Int), 1) catch; 1 end
