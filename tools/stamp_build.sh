#!/bin/bash
# Writes build_id.txt (short git hash + date) so logs and benchmark reports name the exact build. Run before exporting.
cd "$(dirname "$0")/.." || exit 1
echo "$(git rev-parse --short HEAD)-$(date -u +%m%d%H%M)" > build_id.txt
cat build_id.txt
