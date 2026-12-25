#!/bin/bash
# on.sh COMMAND...: runs a command on the Mac inside this session's folder. MAC_CONF is the ssh configuration.
[ -f "$(dirname "$0")/local.sh" ] && . "$(dirname "$0")/local.sh"   # not in git: where the ssh configuration is
exec ssh -F "${MAC_CONF:?set MAC_CONF}" mac "cd ~/verne-lanes && export TMPDIR=\$PWD/tmp JULIA_DEPOT_PATH=\$PWD/depot: JULIA=\$PWD/jl/julia-1.14.0-rc1/bin/julia PATH=\$HOME/.cargo/bin:\$PATH && $*"
