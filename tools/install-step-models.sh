#!/bin/bash
# Reuse the private CPU runtime, installing it if necessary. No CVA model needed.
set -euo pipefail
exec "$(dirname "$0")/install-cva-runtime.sh" "${1:?Usage: tools/install-step-models.sh root@phone}" --steps
