#!/usr/bin/env bash
# On-demand scan for generic, template-looking UI (unslop-anything, MIT, pinned and hash-verified).
# Findings are leads for the design-review skill, not a gate: exit 0 even when there are hits.
# Usage: ./scripts/ui-slop-scan.sh [path...]   (default: both apps)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
require_cmd node
require_cmd curl

commit="69e7774ea0eb5ad1a1bb5933ef766be50a9cc58e"
expected="4c1a74b641025d3f2ebdd830f93f487edae38514e136697c822705e167014d3b"
cache_dir="$REPO_ROOT/.build/ui-slop-scan"
detector="$cache_dir/detect-${commit:0:7}.js"

if [[ ! -f "$detector" ]]; then
    mkdir -p "$cache_dir"
    curl -fsSL --max-time 60 -o "$detector.part" \
        "https://raw.githubusercontent.com/erkamyaman/unslop-anything/$commit/skills/unslop-anything/scripts/detect.js"
    mv "$detector.part" "$detector"
fi
if [[ "$(shasum -a 256 "$detector" | cut -d' ' -f1)" != "$expected" ]]; then
    rm -f "$detector"
    echo "ERROR: detector does not match the reviewed hash; removed it." >&2
    exit 1
fi

targets=("$@")
[[ $# -gt 0 ]] || targets=(Apps/BioCoachIOS/Sources Apps/BioCoachWatch/Sources)

# The bundle is third-party code: no writes, no child processes, no network on macOS.
# It looks for its config in parent folders, so reads cannot be limited to the repo.
runner=(node --permission --allow-fs-read="*")
if command -v sandbox-exec >/dev/null 2>&1; then
    runner=(sandbox-exec -p '(version 1)(allow default)(deny network*)(deny file-write*)' "${runner[@]}")
fi
status=0
"${runner[@]}" "$detector" "${targets[@]}" --platform mobile || status=$?
# The detector exits 2 when it reports findings.
[[ "$status" == "0" || "$status" == "2" ]] || exit "$status"
