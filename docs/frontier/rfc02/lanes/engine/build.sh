#!/bin/bash
# build.sh CPU: the engine as a library that Julia calls (native on the Mac, x86-64-v3 here). Rust's own checks don't apply: it works on raw pointers.
cd "$(dirname "$0")"; case "$(uname -s)" in Darwin) E=dylib;; *) E=so;; esac
RUSTC_BOOTSTRAP=1 nice rustc +${TOOLCHAIN:-1.100.1} --edition 2024 --crate-type cdylib --crate-name lanes -C opt-level=3 -C target-cpu=$1 -C codegen-units=${UNITS:-8} -C panic=abort ${PROF:+--cfg feature=\"prof\"} -o liblanes${PROF:+_prof}.$E lib.rs
