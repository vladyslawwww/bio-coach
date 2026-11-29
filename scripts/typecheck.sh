#!/usr/bin/env bash
# Explicit Swift 6 strict-concurrency typechecking gate (-warnings-as-errors).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
use_xcode_if_clt_lacks_macros

extra_args=()
active_dev_dir="$(xcode-select -p 2>/dev/null || true)"
if [[ "$active_dev_dir" == *CommandLineTools* ]]; then
    clt_frameworks="$active_dev_dir/Library/Developer/Frameworks"
    clt_lib="$active_dev_dir/Library/Developer/usr/lib"
    if [[ -d "$clt_frameworks/Testing.framework" ]]; then
        extra_args+=(
            -Xswiftc -F -Xswiftc "$clt_frameworks"
            -Xlinker -F -Xlinker "$clt_frameworks"
            -Xlinker -rpath -Xlinker "$clt_frameworks"
            -Xlinker -rpath -Xlinker "$clt_lib"
        )
    fi
fi

swift build --build-tests ${extra_args[@]+"${extra_args[@]}"}
