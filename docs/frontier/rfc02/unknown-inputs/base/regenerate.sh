#!/bin/bash
# Keep the arithmetic suite available separately from the full regeneration.
set -euo pipefail
cd "$(dirname "$0")/.."
exec nice -n 19 bun flatten.ts --base
