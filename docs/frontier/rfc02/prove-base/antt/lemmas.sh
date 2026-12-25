#!/bin/bash
# Every lemma of the proofs, a line each: ./lemmas.sh > LEMMAS.txt, then grep it for a word or an operator
cd "$(dirname "$0")/src"; for f in Gcd Mod Fld Lcm Ndigits Invmod Ispow2 Power Binomial IsqrtNum Isqrt SearchMem ReverseMem; do grep -E '^((abbrev|unfoldable) )?pub [^ ]+( \{[^}]*\})? :' $f.antt | sed -E "s/^((abbrev|unfoldable) )?pub /$f: /" | cut -c1-260; done
