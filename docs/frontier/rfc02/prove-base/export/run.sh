#!/bin/bash
# Writes antt/src/Image.antt, MemImage.antt (for the functions with memory), and antt/edges/Edges.antt (3 MB, not in git) with rc1's answers for the kernel to meet
cd "$(dirname "$0")"; j="nice -n 19 ${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia} -O1 --startup-file=no export.jl"
(WHAT=mem $j ../antt/src/MemImage.antt) & (${j/export.jl/mem_edges.jl}) & $j ../antt/src/Image.antt ../antt/edges/Edges.antt; r=$?; wait %1 && wait %2 && exit $r
