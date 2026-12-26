mutable struct Ledger
    counts::Vector{Int}
end
struct Shipment
    ledger::Ledger
end

function reserve!(book, stock, orders)
    remaining = stock - orders
    book.counts[3] = remaining
end

function dispatch(parcel)
    pieces = parcel.ledger.counts[3]
    div(120, pieces)
end

function send()
    book = Ledger([5, 9, 12])
    parcel = Shipment(book)
    reserve!(book, 12, 12)
    i = 0
    while i < 2500
        i += 1
    end
    dispatch(parcel)
end

send()
