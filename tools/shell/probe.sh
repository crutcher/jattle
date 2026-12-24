#!/usr/bin/env bash
# Runs a probe under a memory cap, 1 GB by default: `tools/shell/probe.sh [--mem SIZE] CMD ARGS...`.
#
# For any probe of a limit (deep nesting, deep calls, a large input) through `verne` or a driver. On
# 2026-12-24 a session's probes, beside other builds, filled the machine's memory and the OOM killer
# ended the session. The cap is a cgroup's (`systemd-run --user --scope`, MemoryMax, no swap), which
# counts the memory a process uses, not what it reserves: `verne`'s 1 GiB stack is reserved, so
# `ulimit -v` would refuse it at start. Past the cap the kernel kills the probe alone, and the exit
# status is 137 (said on stderr).
set -euo pipefail

mem=1G
if [[ "${1:-}" == "--mem" ]]; then
    mem="$2"
    shift 2
fi
if [[ $# -eq 0 ]]; then
    echo "usage: tools/shell/probe.sh [--mem SIZE] CMD ARGS..." >&2
    exit 2
fi

set +e
systemd-run --user --scope --quiet -p MemoryMax="$mem" -p MemorySwapMax=0 -- "$@"
status=$?
set -e
if [[ "$status" -eq 137 ]]; then
    echo "probe.sh: killed at the memory cap ($mem)" >&2
fi
exit "$status"
