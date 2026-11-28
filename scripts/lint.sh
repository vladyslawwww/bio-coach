#!/usr/bin/env bash
# Strict SwiftLint wrapper (zero warnings tolerated).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
require_cmd swiftlint

cd "$REPO_ROOT"

# Resolve sourcekitdInProc.framework cleanly across Xcode & CommandLineTools versions.
for candidate in \
    "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib" \
    "/Library/Developer/CommandLineTools/usr/lib"; do
    if [[ -d "$candidate/sourcekitdInProc.framework" ]]; then
        export DYLD_FRAMEWORK_PATH="${candidate}${DYLD_FRAMEWORK_PATH:+:$DYLD_FRAMEWORK_PATH}"
        break
    fi
done

if [[ $# -gt 0 ]]; then
    swiftlint lint --strict --config "$REPO_ROOT/.swiftlint.yml" --quiet "$@"
else
    swiftlint lint --strict --config "$REPO_ROOT/.swiftlint.yml" --quiet
fi
