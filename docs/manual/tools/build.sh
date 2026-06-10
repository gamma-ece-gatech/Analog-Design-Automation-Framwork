#!/usr/bin/env bash
# Build the GAMMA-Flow user manual PDF.
# Requirements: pandoc + tectonic (e.g. `brew install pandoc tectonic`).
set -euo pipefail
MAN="$(cd "$(dirname "$0")/.." && pwd)"
"$MAN/tools/build_appendix.sh"
cd "$MAN"
tectonic main.tex
echo "built: $MAN/main.pdf"
