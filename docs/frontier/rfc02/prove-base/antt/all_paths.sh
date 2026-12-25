#!/bin/bash
# the paths of the second ten, each to src/NAMEPaths.antt and .cache/p/NAME.txt
cd "$(dirname "$0")"; p() { nice -n 19 timeout 280 ./paths.py -j 2 "$@" > .cache/p/$1.txt 2>&1; echo "$1 $? $(date -u +%T)" >> .cache/p/done; }
: > .cache/p/done
(p Cld 'x y' '[ cld_fn, int 0 x, int 0 y ]'; p Clamp 'x l h' '[ clamp_fn, int 0 x, int 0 l, int 0 h ]') &
(p Mod1 'x y' '[ mod1_fn, int 0 x, int 0 y ]'; p Factorial 'n' '[ factorial_fn, int 0 n ]') &
(p Fldmod 'x y' '[ fldmod_fn, int 0 x, int 0 y ]'; p CheckedMul 'x y' '[ checked_mul_fn, int 0 x, int 0 y ]') &
(p Gcdx 'a b' '[ gcdx_fn, int 0 a, int 0 b ]') & (p Powermod 'x p m' '[ powermod_fn, int 0 x, int 0 p, int 0 m ]') &
(p Bitrotate 'x k' '[ bitrotate_fn, int 0 x, int 0 k ]'; p Nextpow 'x' '[ nextpow_fn, int 0 2, int 0 x ]') & wait
