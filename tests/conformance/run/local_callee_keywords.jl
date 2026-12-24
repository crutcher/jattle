# A local called with keyword arguments (#745): it is read after them, as Julia 1.14 reads it, so an
# undefined one is the error only once they are evaluated.
let h
    h((println(1); 2); x = (println(3); 4))
end
