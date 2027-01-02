#!/usr/bin/env bash
# Fast Swift Testing runner across all Spindle SwiftPM packages.
# Automatically handles both full Xcode.app and standalone CommandLineTools installations.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

extra_args=()
active_dev_dir="$(xcode-select -p 2>/dev/null || true)"
if [[ "$active_dev_dir" == *CommandLineTools* ]]; then
    clt_frameworks="$active_dev_dir/Library/Developer/Frameworks"
    clt_lib="$active_dev_dir/Library/Developer/usr/lib"
    if [[ -d "$clt_frameworks/Testing.framework" ]]; then
        extra_args+=(
            --disable-xctest
            --enable-swift-testing
            -Xswiftc -F -Xswiftc "$clt_frameworks"
            -Xlinker -F -Xlinker "$clt_frameworks"
            -Xlinker -rpath -Xlinker "$clt_frameworks"
            -Xlinker -rpath -Xlinker "$clt_lib"
        )
    fi
fi

# The app ships optimised, so its speed is measured optimised too.
if [[ "${SPINDLE_TEST_CONFIGURATION:-debug}" == "release" ]]; then
    extra_args+=(-c release -Xswiftc -enable-testing)
fi

if [[ $# -gt 0 ]]; then
    swift test ${extra_args[@]+"${extra_args[@]}"} --filter "$1"
else
    swift test ${extra_args[@]+"${extra_args[@]}"}
fi
