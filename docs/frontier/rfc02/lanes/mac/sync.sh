#!/bin/bash
# sync.sh DIR...: copies folders of docs/frontier/rfc02/lanes to the Mac.
cd "$(dirname "$0")/.."
[ -f mac/local.sh ] && . mac/local.sh
for d in "$@"; do rsync -aq -e "ssh -F ${MAC_CONF:?set MAC_CONF}" "$d/" "mac:verne-lanes/$d/" & done; wait
