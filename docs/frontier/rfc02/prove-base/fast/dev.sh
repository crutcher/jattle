#!/bin/bash
# The goals that are open, without colours: ./dev.sh [--only PREFIX]
cd "$(dirname "$0")"; ./sync.sh; nice -n 19 timeout 110 bazel run :base_gcd.dev -- "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -v '^INFO\|^Loading\|^Analyzing\|^\[\|^Computing\|^$\|^Target\|bazel-bin'
