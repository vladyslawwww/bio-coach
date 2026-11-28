#!/usr/bin/env bash
# Custom deterministic architecture & invariant linter (Swift equivalent of oxlint-plugin-t3code).
# Physically enforces Bio-Coach's dependency DAG, purity boundaries, and anti-footgun rules.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
errors=0

fail() {
    printf "ARCH ERROR: %s\n" "$1" >&2
    errors=$((errors + 1))
}

# 1. Never track generated .xcodeproj bundles in git.
if git ls-files | grep -qE '\.xcodeproj(/|$)'; then
    fail "Tracked .xcodeproj file found in git. Remove it and rely on project.yml + scripts/gen-xcode.sh."
fi

# 2. Enforce import boundaries across Packages/ and Apps/
check_allowed_imports() {
    local dir="$1"
    local allowed_regex="$2"
    local layer_name="$3"

    while IFS= read -r file; do
        [[ -z "$file" ]] && continue
        while IFS= read -r line; do
            local mod
            mod="$(echo "$line" | sed -E 's/^[[:space:]]*(public |internal |private |@testable )?import[[:space:]]+([A-Za-z0-9_]+).*/\2/')"
            if ! echo "$mod" | grep -qE "^(${allowed_regex})$"; then
                fail "$file: '$layer_name' cannot import '$mod' (allowed: $allowed_regex)"
            fi
        done < <(grep -E '^[[:space:]]*(public |internal |private |@testable )?import[[:space:]]+[A-Za-z0-9_]+' "$file" || true)
    done < <(find "$dir" -name '*.swift' -type f 2>/dev/null)
}

check_allowed_imports "Packages/BioCoachTestSupport/Sources" "Foundation" "BioCoachTestSupport"
check_allowed_imports "Packages/BioCoachDomain/Sources" "Foundation" "BioCoachDomain"
check_allowed_imports "Packages/BioCoachAnalytics/Sources" "Foundation|BioCoachDomain" "BioCoachAnalytics"
check_allowed_imports "Packages/BioCoachSync/Sources" "Foundation|BioCoachDomain|HealthKit|OSLog" "BioCoachSync"
check_allowed_imports "Packages/BioCoachPersistence/Sources" "Foundation|BioCoachDomain|SwiftData|CloudKit|OSLog" "BioCoachPersistence"
check_allowed_imports "Packages/BioCoachCoach/Sources" "Foundation|FoundationNetworking|BioCoachDomain|BioCoachAnalytics|Security|OSLog" "BioCoachCoach"
check_allowed_imports "Apps/BioCoachWatch/Sources" "Foundation|SwiftUI|WatchKit|HealthKit|BioCoachDomain|BioCoachSync|OSLog" "BioCoachWatch"

# 3. Pure determinism in BioCoachAnalytics: ban direct Date() and UUID() constructors in Sources.
while IFS= read -r file; do
    [[ -z "$file" ]] && continue
    if grep -nE '(Date\(\)|UUID\(\))' "$file" >/dev/null; then
        fail "$file: BioCoachAnalytics must stay deterministic (pass explicit dates/IDs instead of calling Date() or UUID())."
    fi
done < <(find "Packages/BioCoachAnalytics/Sources" -name '*.swift' -type f 2>/dev/null)

# 4. Every production package under Packages/* must have at least one test file.
for pkg_dir in Packages/*; do
    [[ -d "$pkg_dir" ]] || continue
    [[ "$(basename "$pkg_dir")" == "BioCoachTestSupport" ]] && continue
    test_count="$(find "$pkg_dir/Tests" -name '*Tests.swift' -type f 2>/dev/null | wc -l | tr -d ' ')"
    if [[ "$test_count" -lt 1 ]]; then
        fail "$pkg_dir is missing unit tests under $pkg_dir/Tests/*Tests.swift"
    fi
done

if [[ "$errors" -gt 0 ]]; then
    printf "Architecture check failed with %d violation(s).\n" "$errors" >&2
    exit 1
fi

printf "Architecture invariants verified (0 violations).\n"
