#!/usr/bin/env bash
# Master deterministic verification gate for Spindle (100% local-to-CI parity).
# Usage:
#   ./scripts/check.sh --changed   (fast local gate: config, budget, arch, symbols, security, freshness, briefs, hierarchy, unslop, format, lint, typecheck, tests)
#   ./scripts/check.sh --all       (full CI pyramid: adds perf-gate, code-metrics, formal-verify, mutation-test, xcodegen)
#   VERBOSE=1 ./scripts/check.sh --all
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

mode="changed"
for arg in "$@"; do
    case "$arg" in
        --all) mode="all" ;;
        --changed) mode="changed" ;;
        --verbose) export VERBOSE=1 ;;
        *)
            printf "Unknown flag: %s\nUsage: %s [--changed|--all] [--verbose]\n" "$arg" "$0" >&2
            exit 1
            ;;
    esac
done

cd "$REPO_ROOT"

run_silent_check "agent-config" "$REPO_ROOT/scripts/check-agent-config.sh"
run_silent_check "vendored-skills" "$REPO_ROOT/scripts/vendored-skills.sh" --check
run_silent_check "vendored-skills-verify" "$REPO_ROOT/scripts/vendored-skills.sh" --verify
run_silent_check "context-budget" "$REPO_ROOT/scripts/context-budget.sh"
run_silent_check "arch-check" "$REPO_ROOT/scripts/arch-check.sh"
run_silent_check "arch-check-verify" "$REPO_ROOT/scripts/arch-check.sh" --verify
run_silent_check "symbol-check" "$REPO_ROOT/scripts/symbol-check.sh"
run_silent_check "feature-map" "$REPO_ROOT/scripts/verify-feature-map.sh"
run_silent_check "docs-drift" "$REPO_ROOT/scripts/gen-docs.sh" --check
run_silent_check "model-hierarchy" "$REPO_ROOT/scripts/model-router.sh" --verify
run_silent_check "review-gate" "$REPO_ROOT/scripts/ci-review-gate.sh" --verify
run_silent_check "release-version" "$REPO_ROOT/scripts/release-version.sh" --verify
run_silent_check "license-dep-audit" "$REPO_ROOT/scripts/license-dep-audit.sh"
run_silent_check "license-dep-verify" "$REPO_ROOT/scripts/license-dep-audit.sh" --verify
run_silent_check "security-scan" "$REPO_ROOT/scripts/security-scan.sh"
run_silent_check "docs-freshness" "$REPO_ROOT/scripts/docs-freshness.sh"
run_silent_check "html-briefs" "$REPO_ROOT/scripts/publish-brief.sh" --check
run_silent_check "unslop" "$REPO_ROOT/scripts/unslop-check.sh" --repo
run_silent_check "swiftformat" "$REPO_ROOT/scripts/format.sh" --check
run_silent_check "swiftlint" "$REPO_ROOT/scripts/lint.sh"
run_silent_check "typecheck" "$REPO_ROOT/scripts/typecheck.sh"
run_silent_check "swift-test" "$REPO_ROOT/scripts/test.sh"

if [[ "$mode" == "all" ]]; then
    run_silent_check "perf-gate" "$REPO_ROOT/scripts/perf-gate.sh"
    run_silent_check "code-metrics" "$REPO_ROOT/scripts/code-metrics.sh"
    run_silent_check "code-metrics-verify" "$REPO_ROOT/scripts/code-metrics.sh" --verify
    run_silent_check "formal-verify" "$REPO_ROOT/scripts/formal-verify.sh"
    # A branch answers for the Swift it changes. A release or a tool upgrade changes none, so every package is
    # sampled.
    mutation_scope=()
    if git rev-parse --quiet --verify origin/develop >/dev/null \
        && ! git diff --quiet --merge-base origin/develop -- 'Packages/*.swift'; then
        mutation_scope=(--changed-since origin/develop)
    fi
    run_silent_check "mutation-test" "$REPO_ROOT/scripts/mutation-test.sh" --min-score 80 --max-mutants 24 \
        ${mutation_scope[@]+"${mutation_scope[@]}"}
    run_silent_check "xcodegen" "$REPO_ROOT/scripts/gen-xcode.sh"
fi

printf "All %s checks passed.\n" "$mode"
