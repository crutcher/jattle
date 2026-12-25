#!/bin/bash
# Writes antt/src/Image.antt, and antt/src/Edges.antt (3 MB, not in git) with rc1's answers for the kernel to meet
cd "$(dirname "$0")"; exec nice -n 19 "${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}" -O1 --startup-file=no export.jl ../antt/src/Image.antt ../antt/src/Edges.antt
