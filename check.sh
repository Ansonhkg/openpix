#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift test
swift build
bin=$(swift build --show-bin-path)
mkdir -p .build/verification
cd .build/verification
"$bin/OpenPix" --verify-openpix "$@"
