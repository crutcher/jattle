local x
local x, y
local x, y, z
local x = 1
local x::Int
local x::Int = 1
local x, y = 1, 2
local x = 1, y = 2
local x, y::Int
local (x, y) = z
local f(x) = 1
local function f(x) end
local x = y = 1
global x
global x, y
global x = 1
global x::Int
global x::Int = 1
global x, y = 1, 2
global x = 1, y = 2
global (x, y) = z
global f(x) = 1
global function f end
global x += 1
const x = 1
const x::Int = 1
const x, y = 1, 2
const (x, y) = z
const x = y = 1
const x = 1, 2
const f = x -> x
const A{T} = B{T, 1}
const A = B{T} where T
global const x = 1
const global x = 1
local const x = 1
const local x = 1
global const x::Int = 1
global const x, y = 1, 2
begin local x end
begin local x = 1; x end
let; global x = 1 end
local x; global y
local
x
global
x
