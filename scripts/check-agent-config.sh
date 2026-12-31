#!/usr/bin/env bash
# Deterministic validation of cross-harness agent configs (OpenCode, Codex, Antigravity, Claude Code, T3 Code).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
errors=0

fail() {
    printf "AGENT-CONFIG ERROR: %s\n" "$1" >&2
    errors=$((errors + 1))
}

# 1. Single source of truth for root instructions.
if [[ ! -f "AGENTS.md" ]]; then
    fail "Missing root AGENTS.md"
fi
if [[ ! -f "CLAUDE.md" ]] || [[ "$(tr -d '[:space:]' < CLAUDE.md)" != "@AGENTS.md" ]]; then
    fail "CLAUDE.md must contain exactly '@AGENTS.md' to avoid instruction drift."
fi

# 2. Required core governance, monorepo, harness, and tooling manifests.
for doc in \
    LICENSE SCOPE.md GLOSSARY.md CONTRIBUTING.md \
    monorepo.json project.yml Package.swift \
    .swiftlint.yml .swiftformat lefthook.yml \
    opencode.json .codex/config.toml .agent/rules/biocoach.md \
    Brewfile mise.toml .agents/context-budget.json .agents/harness/friction-log.tsv \
    specs/license-policy.json; do
    if [[ ! -f "$doc" ]]; then
        fail "Missing required governance/harness file: $doc"
    fi
done

# 3. Cross-harness canonical skills symlinks (.claude, .opencode, .codex, .agent -> ../.agents/skills).
for link_path in .claude/skills .opencode/skills .codex/skills .agent/skills; do
    if [[ ! -L "$link_path" ]]; then
        fail "$link_path must be a symlink to ../.agents/skills"
    elif [[ "$(readlink "$link_path")" != "../.agents/skills" ]]; then
        fail "$link_path symlink target must be '../.agents/skills'"
    fi
done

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
    # Guard against macOS Bash 3.2 `set -u` empty array expansion crashes (`"${arr[@]}"` without `+`).
    if grep -nE '"\$\{extra_args\[@\]\}"' "$sh_file" | grep -qv 'extra_args\[@\]+"'; then
        fail "$sh_file: use \${extra_args[@]+\"\${extra_args[@]}\"} for macOS Bash 3.2 compatibility under set -u"
    fi
done < <(find scripts .claude/hooks -name '*.sh' -type f 2>/dev/null)

# 7. Validate all JSON manifests.
for json_file in .claude/settings.json .github/labels.json monorepo.json opencode.json .agents/context-budget.json .agents/vendored-skills.json specs/feature-map.json specs/model-hierarchy.json specs/license-policy.json; do
    if [[ -f "$json_file" ]]; then
        if ! python3 -m json.tool "$json_file" >/dev/null 2>&1; then
            fail "Invalid JSON in $json_file"
        fi
    fi
done

# 8. Validate all GitHub Actions workflow YAML files with Ruby Psych.
while IFS= read -r yml_file; do
    [[ -z "$yml_file" ]] && continue
    if ! ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$yml_file" >/dev/null 2>&1; then
        fail "Invalid workflow YAML in $yml_file"
    fi
done < <(find .github/workflows -maxdepth 1 \( -name '*.yml' -o -name '*.yaml' \) -type f 2>/dev/null)

if [[ "$errors" -gt 0 ]]; then
    printf "Agent config validation failed with %d error(s).\n" "$errors" >&2
    exit 1
fi

printf "Cross-harness agent configuration verified (OpenCode, Codex, Antigravity, Claude Code, T3 Code: 0 errors).\n"
