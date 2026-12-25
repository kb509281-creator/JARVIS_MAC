#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if command -v shasum >/dev/null; then shasum -a 256 -c archive/SHA256SUMS; else sha256sum -c archive/SHA256SUMS; fi
bash -n Install.command
printf 'Archive checks and installer syntax OK. This is not a macOS build test.\n'
