#!/usr/bin/env bash
# Regenerates BioCoach.xcodeproj deterministically from project.yml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
require_cmd xcodegen

cd "$REPO_ROOT"
xcodegen generate --spec "$REPO_ROOT/project.yml"
