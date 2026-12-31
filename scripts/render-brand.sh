#!/usr/bin/env bash
# Redraws the app icons and logo files from the shapes in Apps/SpindleBrand.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/brand
xcrun swiftc -swift-version 6 Apps/SpindleBrand/Sources/*.swift scripts/brand/main.swift -o .build/brand/render
.build/brand/render
echo "Wrote the app icons and the logo and banner files in docs/assets"
