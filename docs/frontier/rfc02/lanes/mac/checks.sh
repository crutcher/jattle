#!/bin/bash
# checks.sh: the 30 and all small tests against Julia. Prints what isn't "same bits", and how many are. Expected: Endless Writes Before Tell Text QuickSort Same Shape Shifted K1Kind C2Alias give up;
# no: Correlation S1Simd LogisticSGD ParseIntegers XoshiroFill Utf8Length X2Crash; N1Min differs in the sign of a NaN.
cd "$(dirname "$0")/.."; mac/sync.sh tr set
(OUT=.mini4 H=3 W=200 mac/all.sh set/mini4.jl Apart Same Shape ReadTwice Shifted; OUT=.mini3 H=3 W=200 TRACE=1 mac/all.sh set/mini3.jl; H=2 W=200 mac/all.sh set/set.jl; OUT=.mini H=2 W=250 mac/all.sh set/mini.jl Exp Pow4 PowF Log Tanh Swap Reverse SwapRows; OUT=.mini2 H=2 W=200 mac/all.sh set/mini2.jl; OUT=.sealed H=2 W=200 mac/all.sh set/sealed.jl; OUT=.red H=2 W=200 mac/all.sh set/red.jl; OUT=.red2 H=2 W=200 mac/all.sh set/red2.jl; OUT=.red3 H=2 W=200 mac/all.sh set/red3.jl; OUT=.red4 H=2 W=200 mac/all.sh set/red4.jl) | grep -v '^$' | awk '/same bits/{n++; next} {print substr($0,1,180)} END{print n" same bits"}'
