#!/usr/bin/env bash
# Deterministic validation of agent instructions, skills, hooks, and symlinks so config never drifts.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
errors=0

fail() {
    printf "AGENT-CONFIG ERROR: %s\n" "$1" >&2
    errors=$((errors + 1))
}

# 1. Root CLAUDE.md must point directly to @AGENTS.md (single source of truth).
if [[ ! -f "AGENTS.md" ]]; then
    fail "Missing root AGENTS.md"
fi
if [[ ! -f "CLAUDE.md" ]] || [[ "$(tr -d '[:space:]' < CLAUDE.md)" != "@AGENTS.md" ]]; then
    fail "CLAUDE.md must contain exactly '@AGENTS.md' to avoid instruction drift."
fi

# 2. Required core governance docs.
for doc in SCOPE.md GLOSSARY.md CONTRIBUTING.md project.yml Package.swift .swiftlint.yml .swiftformat lefthook.yml; do
    if [[ ! -f "$doc" ]]; then
        fail "Missing required governance/config file: $doc"
    fi
done

# 3. Canonical skills symlink check (.claude/skills -> ../.agents/skills).
if [[ ! -L ".claude/skills" ]]; then
    fail ".claude/skills must be a symlink to ../.agents/skills"
elif [[ "$(readlink .claude/skills)" != "../.agents/skills" ]]; then
    fail ".claude/skills symlink target must be '../.agents/skills'"
fi

# 4. Validate every SKILL.md frontmatter (name matches folder + non-empty description).
for skill_dir in .agents/skills/*; do
    [[ -d "$skill_dir" ]] || continue
    skill_name="$(basename "$skill_dir")"
    skill_file="$skill_dir/SKILL.md"
    if [[ ! -f "$skill_file" ]]; then
        fail "Missing SKILL.md in $skill_dir"
        continue
    fi
    if ! grep -qE "^name:[[:space:]]*${skill_name}$" "$skill_file"; then
        fail "$skill_file frontmatter 'name:' must equal '$skill_name'"
    fi
    if ! grep -qE "^description:[[:space:]]*.+" "$skill_file"; then
        fail "$skill_file is missing a non-empty 'description:' field"
    fi
done

# 5. Every package and app surface must have a local AGENTS.md.
for mod_dir in Packages/* Apps/*; do
    [[ -d "$mod_dir" ]] || continue
    if [[ ! -s "$mod_dir/AGENTS.md" ]]; then
        fail "Missing or empty local AGENTS.md in $mod_dir"
    fi
done

# 6. Validate shell syntax and executable bit for all scripts and hooks.
while IFS= read -r sh_file; do
    [[ -z "$sh_file" ]] && continue
    if ! bash -n "$sh_file"; then
        fail "Shell syntax error in $sh_file"
    fi
    if [[ ! -x "$sh_file" && "$(basename "$sh_file")" != "_lib.sh" ]]; then
        fail "Script is not executable: $sh_file (run chmod +x)"
    fi
done < <(find scripts .claude/hooks -name '*.sh' -type f 2>/dev/null)

# 7. Validate JSON configs (.claude/settings.json, .github/labels.json).
for json_file in .claude/settings.json .github/labels.json; do
    if [[ -f "$json_file" ]]; then
        if ! python3 -m json.tool "$json_file" >/dev/null 2>&1; then
            fail "Invalid JSON in $json_file"
        fi
    fi
done

if [[ "$errors" -gt 0 ]]; then
    printf "Agent config validation failed with %d error(s).\n" "$errors" >&2
    exit 1
fi

printf "Agent configuration verified (0 errors).\n"
