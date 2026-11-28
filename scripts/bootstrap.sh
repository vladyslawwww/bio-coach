#!/usr/bin/env bash
# One-command developer & agent environment bootstrap.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
require_cmd xcodegen
require_cmd swiftlint
require_cmd swiftformat
require_cmd lefthook

lefthook install
./scripts/gen-xcode.sh
./scripts/check.sh --all
printf "Bio-Coach workspace bootstrapped and verified.\n"
