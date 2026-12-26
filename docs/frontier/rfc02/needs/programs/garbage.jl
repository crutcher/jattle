mutable struct Parcel
    number::Int
end

function churn(n)
    p = Parcel(0)
    while n > 0
        p = Parcel(n)
        n = n - 1
    end
    return p.number
end

function t006()
    saved = Parcel(41)
    return churn(8) + saved.number
end
