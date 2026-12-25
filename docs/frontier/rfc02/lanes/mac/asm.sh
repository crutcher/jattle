#!/bin/bash
# asm.sh PATTERN K LINES: on the Mac: the machine code of the K-th function whose name matches.
cd ~/verne-lanes; [ -f tmp/l.s ] || (cd engine && RUSTC_BOOTSTRAP=1 rustc +1.100.1 --edition 2024 --crate-type cdylib --crate-name lanes -C opt-level=3 -C target-cpu=native -C codegen-units=1 -C panic=abort --emit asm -o ../tmp/l.s lib.rs 2>/dev/null)
N=$(grep -n -E "^__.*$1.*:" tmp/l.s | sed -n "$2p" | cut -d: -f1); [ -n "$N" ] || { grep -E "^__.*:" tmp/l.s | head -20; exit; }; sed -n "$N,$((N+$3))p" tmp/l.s
