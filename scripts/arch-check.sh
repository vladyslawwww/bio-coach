#!/usr/bin/env bash
# Custom deterministic monorepo architecture, cycle-detection, and anti-shortcut linter.
# Enforces monorepo.json boundaries, DFS acyclic dependency graph, purity, test presence,
# and ADR-0012 iOS boundaries via a Swift lexical scanner.
# Usage:
#   ./scripts/arch-check.sh            (verify repository architecture)
#   ./scripts/arch-check.sh --verify   (run deterministic self-tests)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" "$@" <<'PY'
from __future__ import annotations
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

repo_root = sys.argv[1]
cli_args = sys.argv[2:]

RETIRED_IOS_VIEW_NAMES = {
    "TrainingView",
    "DailyCoachView",
    "CalendarPlanView",
    "BYOKView",
}
RETIRED_IOS_VIEW_FILES = {f"{name}.swift" for name in RETIRED_IOS_VIEW_NAMES}
TYPE_DECL_KEYWORDS = {"struct", "class", "actor", "enum", "typealias"}
IMPORT_SUBKIND_KEYWORDS = {
    "typealias",
    "struct",
    "class",
    "enum",
    "protocol",
    "let",
    "var",
    "func",
}
NON_IMPORT_PREV_KEYWORDS = {
    "case",
    "func",
    "let",
    "var",
    "enum",
    "struct",
    "class",
    "actor",
    "protocol",
    "typealias",
    "associatedtype",
}


def tokenize_swift(source: str) -> list[tuple[str, str, int]]:
    """Lex Swift source into (kind, text, lineno), skipping comments and string text
    while still lexing expressions inside string interpolations."""
    tokens: list[tuple[str, str, int]] = []
    n = len(source)
    i = 0
    lineno = 1

    def consume_string(hashes: int, multiline: bool) -> None:
        nonlocal i, lineno
        close_delim = ('"""' if multiline else '"') + ("#" * hashes)
        esc_prefix = "\\" + ("#" * hashes)
        while i < n:
            if source.startswith(close_delim, i):
                i += len(close_delim)
                return
            if source.startswith(esc_prefix, i):
                after_esc = i + len(esc_prefix)
                if after_esc < n and source[after_esc] == "(":
                    i = after_esc + 1
                    tokens.append(("punct", "(", lineno))
                    lex_code(stop_on_close_paren=True)
                    continue
                # Escaped character inside string literal
                i = after_esc
                if i < n:
                    if source[i] == "\n":
                        lineno += 1
                    i += 1
                continue
            ch = source[i]
            if ch == "\n":
                lineno += 1
            i += 1

    def consume_extended_regex(hashes: int) -> None:
        nonlocal i, lineno
        close_delim = "/" + ("#" * hashes)
        while i < n:
            if source[i] == "\\" and i + 1 < n:
                if source[i + 1] == "\n":
                    lineno += 1
                i += 2
                continue
            if source.startswith(close_delim, i):
                i += len(close_delim)
                return
            if source[i] == "\n":
                lineno += 1
            i += 1

    BARE_REGEX_PREV_KEYWORDS = {
        "return",
        "case",
        "in",
        "where",
        "try",
        "await",
        "throw",
        "if",
        "else",
        "while",
        "repeat",
        "guard",
        "switch",
        "do",
        "for",
        "let",
        "var",
        "yield",
        "consume",
        "copy",
        "borrowing",
        "consuming",
        "each",
        "any",
        "some",
        "as",
        "is",
        "unsafe",
        "sending",
    }

    def try_consume_bare_regex() -> bool:
        """Consume a Swift bare regex literal `/.../` on a single line when lexically valid."""
        nonlocal i
        # Bare regex cannot start with whitespace/newline or be empty `//`.
        if i + 1 >= n or source[i + 1] in " \t\r\n/":
            return False
        # `/` is division after an operand token on the same line, not a bare regex literal.
        # `?` is allowed because ternary `cond ? /a/ : /b/` takes a regex operand.
        # Prefix `!` (`!/regex/`) is distinct from `postfix_bang` (`x! / 2`).
        if tokens:
            prev_kind, prev_text, prev_line = tokens[-1]
            if prev_line == lineno:
                if prev_kind in {"backtick_ident", "other", "postfix_bang"}:
                    return False
                if prev_kind == "ident" and prev_text not in BARE_REGEX_PREV_KEYWORDS:
                    return False
                if prev_kind == "punct" and prev_text in {")", "]", "}"}:
                    return False
        j = i + 1
        char_class_depth = 0
        last_was_escaped = False
        while j < n:
            c = source[j]
            if c in "\r\n":
                return False
            if c == "\\" and j + 1 < n and source[j + 1] not in "\r\n":
                last_was_escaped = True
                j += 2
                continue
            if char_class_depth > 0:
                if c == "[":
                    char_class_depth += 1
                elif c == "]":
                    char_class_depth -= 1
                last_was_escaped = False
                j += 1
                continue
            if c == "[":
                char_class_depth = 1
                last_was_escaped = False
                j += 1
                continue
            if c == "/":
                if not last_was_escaped and source[j - 1] in " \t":
                    return False
                i = j + 1
                return True
            last_was_escaped = False
            j += 1
        return False

    def lex_code(stop_on_close_paren: bool = False) -> None:
        nonlocal i, lineno
        paren_depth = 0
        while i < n:
            ch = source[i]
            nxt = source[i + 1] if i + 1 < n else ""

            # Whitespace
            if ch in " \t\r\n":
                if ch == "\n":
                    lineno += 1
                i += 1
                continue

            # Line comment
            if ch == "/" and nxt == "/":
                i += 2
                while i < n and source[i] != "\n":
                    i += 1
                continue

            # Nested block comment
            if ch == "/" and nxt == "*":
                i += 2
                depth = 1
                while i < n and depth > 0:
                    c0 = source[i]
                    c1 = source[i + 1] if i + 1 < n else ""
                    if c0 == "/" and c1 == "*":
                        depth += 1
                        i += 2
                    elif c0 == "*" and c1 == "/":
                        depth -= 1
                        i += 2
                    else:
                        if c0 == "\n":
                            lineno += 1
                        i += 1
                continue

            # Bare regex literal `/.../`
            if ch == "/" and try_consume_bare_regex():
                tokens.append(("other", "/regex/", lineno))
                continue

            # String literal or extended regex literal (optional raw #...# prefix)
            if ch == "#" or ch == '"':
                j = i
                while j < n and source[j] == "#":
                    j += 1
                hashes = j - i
                if hashes > 0 and j < n and source[j] == "/":
                    i = j + 1
                    consume_extended_regex(hashes)
                    tokens.append(("other", "#/regex/#", lineno))
                    continue
                if j < n and source[j] == '"':
                    is_multiline = False
                    if source.startswith('"""', j):
                        k = j + 3
                        while k < n and source[k] in " \t":
                            k += 1
                        if k < n and source[k] in "\r\n":
                            is_multiline = True
                    if is_multiline:
                        i = j + 3
                        consume_string(hashes, multiline=True)
                    else:
                        i = j + 1
                        consume_string(hashes, multiline=False)
                    tokens.append(("other", '""', lineno))
                    continue

            # Backticked identifier
            if ch == "`":
                end = source.find("`", i + 1)
                nl = source.find("\n", i + 1)
                if end != -1 and (nl == -1 or end < nl):
                    inner = source[i + 1 : end]
                    tokens.append(("backtick_ident", inner, lineno))
                    i = end + 1
                    continue

            # Regular identifier / keyword
            if ch.isalpha() or ch == "_":
                start = i
                i += 1
                while i < n and (source[i].isalnum() or source[i] == "_"):
                    i += 1
                tokens.append(("ident", source[start:i], lineno))
                continue

            # Numeric literal
            if ch.isdigit():
                start = i
                i += 1
                while i < n and (source[i].isalnum() or source[i] == "_"):
                    i += 1
                tokens.append(("other", source[start:i], lineno))
                continue

            # Track parens inside string interpolation
            if stop_on_close_paren:
                if ch == "(":
                    paren_depth += 1
                elif ch == ")":
                    if paren_depth == 0:
                        tokens.append(("punct", ")", lineno))
                        i += 1
                        return
                    paren_depth -= 1

            if ch == "!":
                # Postfix `!` (force-unwrap) is directly attached to an operand on its left (`x!`),
                # whereas prefix `!` (`!/regex/`) has whitespace or an operator/delimiter on its left.
                attached_left = i > 0 and source[i - 1] not in " \t\r\n"
                if (
                    attached_left
                    and tokens
                    and tokens[-1][2] == lineno
                    and (
                        tokens[-1][0] in {"backtick_ident", "other"}
                        or (tokens[-1][0] == "ident" and tokens[-1][1] not in BARE_REGEX_PREV_KEYWORDS)
                        or (tokens[-1][0] == "punct" and tokens[-1][1] in {")", "]", "}"})
                    )
                ):
                    tokens.append(("postfix_bang", "!", lineno))
                else:
                    tokens.append(("punct", "!", lineno))
                i += 1
                continue

            tokens.append(("punct", ch, lineno))
            i += 1

    lex_code(stop_on_close_paren=False)
    return tokens


def load_yaml_file(path: str) -> object:
    """Parse YAML via PyYAML or Ruby stdlib YAML; fail closed if neither is available or YAML is invalid."""
    try:
        import yaml  # type: ignore

        with open(path, "r", encoding="utf-8") as fh:
            return yaml.safe_load(fh)
    except ImportError:
        pass
    except Exception as exc:
        raise RuntimeError(f"Failed to parse YAML {path}: {exc}") from exc

    proc = subprocess.run(
        [
            "ruby",
            "-ryaml",
            "-rjson",
            "-e",
            "data = YAML.safe_load(File.read(ARGV[0]), aliases: true); puts JSON.generate(data)",
            path,
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Failed to parse YAML {path} (install PyYAML or ruby): {proc.stderr.strip()}"
        )
    return json.loads(proc.stdout)


def extract_sources_from_targets_dict(
    targets: object, spec_label: str
) -> dict[str, list[tuple[str, bool]]]:
    """Return mapping of target -> list of (path, is_optional)."""
    if targets is None:
        return {}
    if not isinstance(targets, dict):
        raise RuntimeError(f"Expected 'targets' mapping in {spec_label}.")
    result: dict[str, list[tuple[str, bool]]] = {}
    for raw_target_name, target_cfg in targets.items():
        target_name = str(raw_target_name)
        if not isinstance(target_cfg, dict):
            continue
        raw_sources = target_cfg.get("sources")
        if raw_sources is None:
            result[target_name] = []
            continue
        entries = raw_sources if isinstance(raw_sources, list) else [raw_sources]
        paths: list[tuple[str, bool]] = []
        for entry in entries:
            if isinstance(entry, str) and entry.strip():
                paths.append((entry.strip(), False))
            elif isinstance(entry, dict) and isinstance(entry.get("path"), str) and entry["path"].strip():
                is_optional = bool(entry.get("optional", False))
                paths.append((entry["path"].strip(), is_optional))
            else:
                raise RuntimeError(
                    f"Unsupported source entry {entry!r} under targets.{target_name}.sources in {spec_label}."
                )
        result[target_name] = paths
    return result


def parse_project_target_sources_via_yaml(
    project_yml_path: str,
    repo_root_dir: str,
    effective_dir: str | None = None,
    apply_prefix: str = "",
    visited: set[str] | None = None,
) -> dict[str, list[tuple[str, bool]]]:
    """Parse project.yml (and nested `include` specs) matching XcodeGen's bottom-up
    relativePaths semantics, failing closed on templates."""
    abs_spec = os.path.realpath(project_yml_path)
    if visited is None:
        visited = set()
    if abs_spec in visited:
        raise RuntimeError(f"Circular XcodeGen include detected involving {project_yml_path}.")
    visited.add(abs_spec)

    parsed = load_yaml_file(project_yml_path)
    if not isinstance(parsed, dict):
        raise RuntimeError(f"Expected YAML mapping at root of {project_yml_path}.")

    # Fail closed on XcodeGen template composition when xcodegen CLI is unavailable.
    if parsed.get("targetTemplates"):
        raise RuntimeError(
            f"Unsupported XcodeGen 'targetTemplates' in {project_yml_path} without xcodegen CLI."
        )
    targets_raw = parsed.get("targets")
    if isinstance(targets_raw, dict):
        for tname, tcfg in targets_raw.items():
            if isinstance(tcfg, dict) and (tcfg.get("templates") or tcfg.get("templateAttributes")):
                raise RuntimeError(
                    f"Unsupported XcodeGen target templates on '{tname}' in {project_yml_path} without xcodegen CLI."
                )

    merged: dict[str, list[tuple[str, bool]]] = {}
    curr_effective = effective_dir if effective_dir is not None else repo_root_dir

    def merge_entries(
        into: dict[str, list[tuple[str, bool]]],
        src_map: dict[str, list[tuple[str, bool]]],
    ) -> None:
        for tname, tentries in src_map.items():
            bucket = into.setdefault(tname, [])
            for item in tentries:
                if item not in bucket:
                    bucket.append(item)

    # Process included specs first (matching XcodeGen include inheritance order and SpecFile path prefixing).
    raw_includes = parsed.get("include")
    if raw_includes is not None:
        inc_entries = raw_includes if isinstance(raw_includes, list) else [raw_includes]
        for inc in inc_entries:
            relative_paths = True
            if isinstance(inc, str):
                inc_rel = inc
            elif isinstance(inc, dict) and isinstance(inc.get("path"), str):
                inc_rel = inc["path"]
                if isinstance(inc.get("enable"), bool) and not inc["enable"]:
                    continue
                if isinstance(inc.get("relativePaths"), bool):
                    relative_paths = inc["relativePaths"]
            else:
                raise RuntimeError(f"Unsupported XcodeGen include entry {inc!r} in {project_yml_path}.")
            if relative_paths:
                inc_path = os.path.normpath(os.path.join(curr_effective, inc_rel))
                child_effective = os.path.dirname(os.path.abspath(inc_path))
                rel_pref = os.path.relpath(child_effective, curr_effective)
                child_prefix = "" if rel_pref == "." else rel_pref
            else:
                inc_path = os.path.normpath(os.path.join(repo_root_dir, inc_rel))
                child_effective = repo_root_dir
                child_prefix = ""
            if not os.path.isfile(inc_path):
                raise RuntimeError(
                    f"Missing XcodeGen included spec '{inc_rel}' referenced from {project_yml_path}."
                )
            sub_map = parse_project_target_sources_via_yaml(
                inc_path,
                repo_root_dir,
                effective_dir=child_effective,
                apply_prefix=child_prefix,
                visited=visited,
            )
            merge_entries(merged, sub_map)

    own_map = extract_sources_from_targets_dict(targets_raw, project_yml_path)
    merge_entries(merged, own_map)

    if apply_prefix:
        prefixed: dict[str, list[tuple[str, bool]]] = {}
        for tname, tentries in merged.items():
            prefixed[tname] = [
                (
                    os.path.normpath(p) if os.path.isabs(p) else os.path.normpath(os.path.join(apply_prefix, p)),
                    is_opt,
                )
                for p, is_opt in tentries
            ]
        return prefixed
    return merged


def parse_project_target_sources(
    project_yml_path: str, use_xcodegen: bool = True
) -> dict[str, list[tuple[str, bool]]]:
    """Resolve XcodeGen target sources via `xcodegen dump --type parsed-json` when available,
    falling back to recursive YAML parsing (with fail-closed template checks)."""
    if not os.path.isfile(project_yml_path):
        return {}

    repo_root_dir = os.path.dirname(os.path.abspath(project_yml_path))
    if use_xcodegen and shutil.which("xcodegen"):
        proc = subprocess.run(
            ["xcodegen", "dump", "--spec", project_yml_path, "--type", "parsed-json"],
            cwd=repo_root_dir,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"xcodegen dump failed for {project_yml_path}: {proc.stderr.strip() or proc.stdout.strip()}"
            )
        parsed = json.loads(proc.stdout)
        if not isinstance(parsed, dict):
            raise RuntimeError(f"Unexpected xcodegen dump payload for {project_yml_path}.")
        return extract_sources_from_targets_dict(parsed.get("targets"), project_yml_path)

    return parse_project_target_sources_via_yaml(
        project_yml_path, repo_root_dir, effective_dir=repo_root_dir, apply_prefix=""
    )


def extract_imports(tokens: list[tuple[str, str, int]]) -> list[tuple[str, int]]:
    """Return list of (module_name, lineno) for Swift import declarations."""
    imports: list[tuple[str, int]] = []
    count = len(tokens)
    for idx, (kind, text, lineno) in enumerate(tokens):
        if kind != "ident" or text != "import":
            continue
        if idx > 0:
            prev_kind, prev_text, _ = tokens[idx - 1]
            if prev_kind == "punct" and prev_text in {".", ":", "(", ","}:
                continue
            if prev_kind == "ident" and prev_text in NON_IMPORT_PREV_KEYWORDS:
                continue
        if idx + 1 >= count:
            continue
        nxt_kind, nxt_text, _ = tokens[idx + 1]
        if nxt_kind == "punct" and nxt_text in {":", "(", "=", ".", ",", ")", "}", "]"}:
            continue
        target_idx = idx + 1
        if (
            nxt_kind == "ident"
            and nxt_text in IMPORT_SUBKIND_KEYWORDS
            and idx + 2 < count
            and tokens[idx + 2][0] in {"ident", "backtick_ident"}
        ):
            target_idx = idx + 2
        mod_kind, mod_name, mod_line = tokens[target_idx]
        if mod_kind in {"ident", "backtick_ident"}:
            imports.append((mod_name, mod_line))
    return imports


def check_ios_adr0012_tokens(rel_file: str, tokens: list[tuple[str, str, int]]) -> list[str]:
    """Check tokenized Swift file for retired pre-ADR-0012 views and non-BYOK MacBridge references."""
    issues: list[str] = []
    count = len(tokens)
    for idx, (kind, text, lineno) in enumerate(tokens):
        if kind == "ident" and text in TYPE_DECL_KEYWORDS and idx + 1 < count:
            nxt_kind, nxt_text, nxt_line = tokens[idx + 1]
            if nxt_kind in {"ident", "backtick_ident"} and nxt_text in RETIRED_IOS_VIEW_NAMES:
                issues.append(
                    f"{rel_file}:{nxt_line}: retired pre-ADR-0012 view type '{nxt_text}' "
                    "cannot be reintroduced in BioCoachIOS (use FitNotes/BYOK surfaces and sync specs/feature-map.json)."
                )
        if kind in {"ident", "backtick_ident"} and text.startswith("MacBridge"):
            issues.append(
                f"{rel_file}:{lineno}: BioCoachIOS cannot reference non-BYOK runtime symbol '{text}' "
                "(ADR-0012 requires BYOK-only AI runtime in iOS)."
            )
    return issues


def check_repository(
    root_dir: str, check_git_tracked: bool = True, use_xcodegen: bool = True
) -> tuple[list[str], int]:
    manifest_path = os.path.join(root_dir, "monorepo.json")
    errors: list[str] = []

    def fail(msg: str) -> None:
        errors.append(msg)

    # 1. Never track generated .xcodeproj bundles in git.
    if check_git_tracked:
        tracked = subprocess.check_output(["git", "ls-files"], cwd=root_dir, text=True).splitlines()
        for f in tracked:
            if re.search(r"\.xcodeproj(/|$)", f):
                fail(
                    f"Tracked .xcodeproj file found in git: {f}. Edit project.yml and run ./scripts/gen-xcode.sh."
                )

    # 2. Load monorepo.json manifest and verify every directory under Packages/ and Apps/ is declared.
    if not os.path.isfile(manifest_path):
        fail("Missing monorepo.json manifest at repository root.")
        return errors, 0

    with open(manifest_path, "r", encoding="utf-8") as fh:
        manifest = json.load(fh)

    layer_rank = {layer["name"]: layer["rank"] for layer in manifest.get("layers", [])}
    modules: dict[str, dict] = manifest.get("modules", {})

    declared_paths = {m["path"] for m in modules.values()}
    for container in ("Packages", "Apps"):
        abs_root = os.path.join(root_dir, container)
        if not os.path.isdir(abs_root):
            continue
        for entry in sorted(os.listdir(abs_root)):
            rel = f"{container}/{entry}"
            if os.path.isdir(os.path.join(root_dir, rel)) and rel not in declared_paths:
                fail(f"Undeclared monorepo module directory '{rel}'. Register it in monorepo.json.")

    # 3. Verify layer rank monotonicity and ZERO circular dependencies (DFS 3-color cycle detector).
    graph: dict[str, list[str]] = {}
    for name, cfg in modules.items():
        deps = cfg.get("allowedInternalDeps", [])
        graph[name] = deps
        my_rank = layer_rank.get(cfg.get("layer", ""), -1)
        if my_rank < 0:
            fail(f"Module '{name}' references unknown layer '{cfg.get('layer')}'.")
        for dep in deps:
            if dep not in modules:
                fail(f"Module '{name}' declares unknown internal dependency '{dep}'.")
                continue
            dep_rank = layer_rank.get(modules[dep].get("layer", ""), -1)
            if dep_rank >= my_rank and not (
                cfg.get("layer") == "engine" and modules[dep].get("layer") == "domain"
            ):
                if dep_rank > my_rank:
                    fail(
                        f"Layer violation: '{name}' (layer {cfg['layer']}, rank {my_rank}) "
                        f"cannot depend on higher-rank '{dep}' (layer {modules[dep]['layer']}, rank {dep_rank})."
                    )
                elif dep_rank == my_rank:
                    fail(
                        f"Same-layer coupling violation: '{name}' cannot depend on sibling '{dep}' "
                        f"in layer '{cfg['layer']}'. Extract shared types to a lower layer."
                    )

    WHITE, GRAY, BLACK = 0, 1, 2
    color = {node: WHITE for node in graph}
    stack: list[str] = []

    def dfs(node: str) -> None:
        color[node] = GRAY
        stack.append(node)
        for nxt in graph.get(node, []):
            if nxt not in color:
                continue
            if color[nxt] == GRAY:
                cycle_start = stack.index(nxt)
                cycle = " -> ".join(stack[cycle_start:] + [nxt])
                fail(f"Circular module dependency detected in monorepo.json: {cycle}")
            elif color[nxt] == WHITE:
                dfs(nxt)
        stack.pop()
        color[node] = BLACK

    for node in sorted(graph):
        if color[node] == WHITE:
            dfs(node)

    # Discover additional Xcode target source roots and explicit Swift files from project.yml.
    try:
        target_sources = parse_project_target_sources(
            os.path.join(root_dir, "project.yml"), use_xcodegen=use_xcodegen
        )
    except RuntimeError as exc:
        fail(str(exc))
        target_sources = {}

    def module_swift_files(mod_name: str, cfg: dict) -> list[str]:
        roots: list[str] = [os.path.join(root_dir, cfg["path"], "Sources")]
        extra_targets = [mod_name]
        if mod_name == "BioCoachIOS":
            extra_targets.append("BioCoachRestWidget")
        seen_roots = {os.path.normpath(r) for r in roots}
        for tgt in extra_targets:
            for rel_src, is_optional in target_sources.get(tgt, []):
                abs_src = os.path.normpath(os.path.join(root_dir, rel_src))
                if not os.path.exists(abs_src):
                    if is_optional:
                        continue
                    fail(
                        f"project.yml target '{tgt}' declares missing source path '{rel_src}'."
                    )
                    continue
                if abs_src not in seen_roots:
                    seen_roots.add(abs_src)
                    roots.append(abs_src)

        swift_files: list[str] = []
        seen_files: set[str] = set()
        for src_entry in roots:
            if os.path.isfile(src_entry):
                if src_entry.endswith(".swift") and src_entry not in seen_files:
                    seen_files.add(src_entry)
                    swift_files.append(src_entry)
                continue
            for walk_root, dirnames, files in os.walk(src_entry):
                dirnames.sort()
                for fname in sorted(files):
                    if not fname.endswith(".swift"):
                        continue
                    fpath = os.path.normpath(os.path.join(walk_root, fname))
                    if fpath not in seen_files:
                        seen_files.add(fpath)
                        swift_files.append(fpath)
        return swift_files

    # 4. Scan actual Swift imports across every module's Swift inputs and enforce purity + ADR-0012 iOS guards.
    actual_edges: dict[str, set[str]] = {name: set() for name in modules}
    for name, cfg in modules.items():
        primary_src = os.path.join(root_dir, cfg["path"], "Sources")
        allowed = set(cfg.get("allowedInternalDeps", [])) | set(cfg.get("allowedExternalImports", []))
        if not os.path.isdir(primary_src):
            fail(f"Module '{name}' is missing Sources/ directory at {cfg['path']}/Sources.")
            continue

        for fpath in module_swift_files(name, cfg):
            fname = os.path.basename(fpath)
            rel_file = os.path.relpath(fpath, root_dir)

            if name == "BioCoachIOS" and fname in RETIRED_IOS_VIEW_FILES:
                fail(
                    f"{rel_file}: retired pre-ADR-0012 view '{fname}' cannot be reintroduced in BioCoachIOS "
                    "(use FitNotes/BYOK surfaces and keep specs/feature-map.json in sync)."
                )

            with open(fpath, "r", encoding="utf-8") as fh:
                content = fh.read()
            tokens = tokenize_swift(content)

            for imported, lineno in extract_imports(tokens):
                if imported in modules:
                    actual_edges[name].add(imported)
                    if imported == name:
                        fail(f"{rel_file}:{lineno}: module '{name}' cannot self-import.")
                if imported not in allowed:
                    fail(
                        f"{rel_file}:{lineno}: '{name}' cannot import '{imported}' "
                        f"(allowed: {', '.join(sorted(allowed))})"
                    )

            if name == "BioCoachIOS":
                errors.extend(check_ios_adr0012_tokens(rel_file, tokens))

            if cfg.get("deterministicSourcesOnly"):
                if re.search(r"\b(Date\(\)|UUID\(\))", content):
                    fail(
                        f"{rel_file}: '{name}' must stay deterministic "
                        "(pass explicit dates/IDs instead of calling Date() or UUID())."
                    )

        if cfg.get("requiresUnitTests"):
            tests_dir = os.path.join(root_dir, cfg["path"], "Tests")
            test_files = []
            if os.path.isdir(tests_dir):
                for _, _, fs in os.walk(tests_dir):
                    test_files.extend(f for f in fs if f.endswith("Tests.swift"))
            if not test_files:
                fail(f"Module '{name}' is missing unit tests under {cfg['path']}/Tests/*Tests.swift.")

    # 5. Also run DFS cycle detection on actual observed Swift imports (belt-and-suspenders).
    obs_color = {node: WHITE for node in actual_edges}
    obs_stack: list[str] = []

    def obs_dfs(node: str) -> None:
        obs_color[node] = GRAY
        obs_stack.append(node)
        for nxt in sorted(actual_edges.get(node, set())):
            if obs_color[nxt] == GRAY:
                idx = obs_stack.index(nxt)
                fail("Circular Swift import graph detected: " + " -> ".join(obs_stack[idx:] + [nxt]))
            elif obs_color[nxt] == WHITE:
                obs_dfs(nxt)
        obs_stack.pop()
        obs_color[node] = BLACK

    for node in sorted(actual_edges):
        if obs_color[node] == WHITE:
            obs_dfs(node)

    return errors, len(modules)


def run_self_tests() -> None:
    # 1. Lexer & token checks for comments, multiline/raw strings, interpolation, backticks, and imports.
    clean_strings = '''
import SwiftUI
// MacBridgeCoach TrainingView
/* nested /* MacBridgeTransport struct TrainingView {} */ comment */
let plain = "MacBridgeCoach struct TrainingView {}"
let raw = #"quote " /* MacBridgeTransport struct DailyCoachView {}"#
let multi = """
" /*
MacBridgeService
struct CalendarPlanView {}
"""
let rawMulti = #"""
""" /*
MacBridgePairing
struct BYOKView {}
"""#
let extRegex = #/MacBridgeCoach struct TrainingView {}/#
let escapedExtRegex = #/abc\/#MacBridgeCoach/#
let bareRegex = /MacBridgeTransport/
let ternaryRegex = Bool.random() ? /MacBridgeCoach/ : /normal/
var yieldRegex: Regex<Substring> { _read { yield /MacBridgeCoach/ } }
let escapedTrailingSpaceRegex = /MacBridgeCoach\ /
let prefixBangRegex = !/MacBridgeCoach/.contains(captureNamed: "ok")
let divisionRatio = 100 / 2 + 50 / 5
'''
    toks_clean = tokenize_swift(clean_strings)
    assert extract_imports(toks_clean) == [("SwiftUI", 2)], f"unexpected imports: {extract_imports(toks_clean)}"
    assert check_ios_adr0012_tokens("Clean.swift", toks_clean) == [], (
        f"false positive on strings/comments/regexes: {check_ios_adr0012_tokens('Clean.swift', toks_clean)}"
    )

    # 2. Retired view declarations across comments, newlines, backticks, raw/multiline strings, and regexes.
    retired_cases = [
        ("inline_comment", "struct/**/TrainingView {}"),
        ("newline", "struct\nTrainingView {}"),
        ("backtick", "struct `TrainingView` {}"),
        ("after_raw_string", 'let s = #"quote " /*"#\nstruct DailyCoachView {}'),
        ("after_multiline_string", 'let m = """\n" /*\n"""\nclass CalendarPlanView {}'),
        ("after_extended_regex_quote", 'let pattern = #/["]/#\nstruct TrainingView {}'),
        ("after_escaped_ext_regex_quote", 'let pattern = #/abc\\/#["]/#\nstruct TrainingView {}'),
        ("after_bare_regex_quote", 'let pattern = /["]/\nstruct DailyCoachView {}'),
        ("after_escaped_trailing_space_regex", 'let pattern = /["]\\ /\nstruct TrainingView {}'),
        ("after_prefix_bang_regex", 'let result = !/["]/.contains(captureNamed: "quote")\nstruct TrainingView {}'),
        ("after_ternary_bare_regex_quote", 'let pattern = Bool.random() ? /["]/ : /normal/\nstruct TrainingView {}'),
        ("after_yield_bare_regex_quote", 'var pattern: Regex<Substring> { _read { yield /["]/ } }\nstruct TrainingView {}'),
        ("typealias", "typealias `BYOKView` = Int"),
    ]
    for label, src in retired_cases:
        issues = check_ios_adr0012_tokens(f"{label}.swift", tokenize_swift(src))
        assert len(issues) == 1 and "retired pre-ADR-0012 view type" in issues[0], (
            f"failed to catch retired view case '{label}': {issues}"
        )

    # 3. Non-BYOK MacBridge symbols in code and string interpolation (including MacBridgeTransport).
    macbridge_cases = [
        ("transport", "let t: MacBridgeTransport? = nil"),
        ("backtick_symbol", "let x = `MacBridgeCoach`.self"),
        ("interpolation", 'let msg = "\\(MacBridgeTransport.self)"'),
        ("raw_interpolation", 'let msg = #"prefix \\#(MacBridgeService.self) suffix"#'),
        ("multiline_interpolation", 'let msg = """\n\\(MacBridgePairing.self)\n"""'),
    ]
    for label, src in macbridge_cases:
        issues = check_ios_adr0012_tokens(f"{label}.swift", tokenize_swift(src))
        assert len(issues) == 1 and "MacBridge" in issues[0], (
            f"failed to catch MacBridge case '{label}': {issues}"
        )

    # 4. Comment-prefixed, newline, backticked, regex-preceded, and submodule-kind FoundationModels imports.
    import_cases = [
        ("block_comment", "/* comment */ import FoundationModels"),
        ("newline", "import\nFoundationModels"),
        ("backtick", "import `FoundationModels`"),
        ("subkind", "import struct FoundationModels.LanguageModelSession"),
        ("after_extended_regex_quote", 'let pattern = #/["]/#\nimport FoundationModels'),
        ("after_escaped_ext_regex_quote", 'let pattern = #/abc\\/#["]/#\nimport FoundationModels'),
        ("after_bare_regex_quote", 'let pattern = /["]/\nimport FoundationModels'),
        ("after_ternary_bare_regex_quote", 'let pattern = Bool.random() ? /["]/ : /normal/\nimport FoundationModels'),
    ]
    for label, src in import_cases:
        found = [m for m, _ in extract_imports(tokenize_swift(src))]
        assert "FoundationModels" in found, f"failed to extract import in '{label}': {found}"

    # 5. End-to-end temporary repo check covering YAML flow sequences, quoted target keys, inline comments, and explicit files.
    with tempfile.TemporaryDirectory() as td:
        os.makedirs(os.path.join(td, "Apps", "BioCoachIOS", "Sources"))
        os.makedirs(os.path.join(td, "Apps", "BioCoachIOS", "RestTimerShared"))
        with open(os.path.join(td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump(
                {
                    "layers": [{"rank": 4, "name": "apps"}],
                    "modules": {
                        "BioCoachIOS": {
                            "path": "Apps/BioCoachIOS",
                            "layer": "apps",
                            "allowedInternalDeps": [],
                            "allowedExternalImports": ["Foundation", "SwiftUI"],
                            "requiresUnitTests": False,
                        }
                    },
                },
                fh,
            )
        # 5a: Block list with quoted target key, inline YAML comments, and explicit Swift file.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                '  "BioCoachIOS":\n'
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: Apps/BioCoachIOS/RestTimerShared # shared directory\n"
                "      - path: Apps/BioCoachIOS/Single.swift # explicit Swift file\n"
            )
        with open(os.path.join(td, "Apps", "BioCoachIOS", "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "import SwiftUI\n"
                "struct CleanApp {\n"
                '    var pattern: Regex<Substring> { _read { yield /["]/ } }\n'
                "}\n"
                "struct TrainingView {}\n"
            )
        with open(
            os.path.join(td, "Apps", "BioCoachIOS", "RestTimerShared", "BadShared.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write(
                "/* sneaky */ import FoundationModels\n"
                "struct/**/TrainingView {}\n"
                "let transport: MacBridgeTransport? = nil\n"
            )
        with open(
            os.path.join(td, "Apps", "BioCoachIOS", "Single.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write(
                'let pattern = #/abc\\/#["]/#\n'
                "import FoundationModels\n"
                "struct DailyCoachView {}\n"
            )
        errs, _ = check_repository(td, check_git_tracked=False)
        joined = "\n".join(errs)
        assert any("App.swift" in e and "TrainingView" in e for e in errs), (
            f"missing yield-regex App.swift TrainingView error: {errs}"
        )
        assert "BadShared.swift" in joined and "FoundationModels" in joined, (
            f"missing RestTimerShared FoundationModels error: {errs}"
        )
        assert "BadShared.swift" in joined and "TrainingView" in joined, (
            f"missing RestTimerShared TrainingView error: {errs}"
        )
        assert "BadShared.swift" in joined and "MacBridgeTransport" in joined, (
            f"missing RestTimerShared MacBridgeTransport error: {errs}"
        )
        assert any("Single.swift" in e and "DailyCoachView" in e for e in errs), (
            f"missing explicit Single.swift error: {errs}"
        )
        assert any("Single.swift" in e and "FoundationModels" in e for e in errs), (
            f"missing explicit Single.swift FoundationModels error: {errs}"
        )

        # 5b: YAML flow sequence `sources: [ ... ]` with explicit file.
        with open(os.path.join(td, "Apps", "BioCoachIOS", "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import SwiftUI\nstruct CleanApp {}\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources: [Apps/BioCoachIOS/Sources, Apps/BioCoachIOS/Single.swift]\n"
            )
        errs_flow, _ = check_repository(td, check_git_tracked=False)
        assert any("Single.swift" in e and "DailyCoachView" in e for e in errs_flow), (
            f"missing flow-sequence Single.swift DailyCoachView error: {errs_flow}"
        )
        assert any("Single.swift" in e and "FoundationModels" in e for e in errs_flow), (
            f"missing flow-sequence Single.swift FoundationModels error: {errs_flow}"
        )

        # 5c: Nested XcodeGen `include` specs (project.yml -> Config/outer.yml -> inner/ios.yml)
        # verified end-to-end with BOTH xcodegen dump AND YAML fallback (xcodegen absent).
        os.makedirs(os.path.join(td, "Config", "inner"))
        os.makedirs(os.path.join(td, "Config", "Config", "inner"))
        # Clean decoy at the wrong double-rebased path to prove nested rebasing never double-prefixes.
        with open(
            os.path.join(td, "Config", "Config", "inner", "ReviewSingle.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write("import SwiftUI\nstruct DecoyClean {}\n")
        with open(
            os.path.join(td, "Config", "inner", "ReviewSingle.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write(
                'let pattern = /["]\\ /\n'
                'let result = !/["]/.contains(captureNamed: "quote")\n'
                "import FoundationModels\n"
                "struct DailyCoachView {}\n"
            )
        with open(os.path.join(td, "Config", "inner", "ios.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  BioCoachIOS:\n"
                "    sources:\n"
                "      - path: ReviewSingle.swift\n"
            )
        with open(os.path.join(td, "Config", "outer.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - inner/ios.yml\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "include:\n"
                "  - Config/outer.yml\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_inc, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert any("Config/inner/ReviewSingle.swift" in e and "DailyCoachView" in e for e in errs_inc), (
                f"{mode_label} missed nested include DailyCoachView error: {errs_inc}"
            )
            assert any("Config/inner/ReviewSingle.swift" in e and "FoundationModels" in e for e in errs_inc), (
                f"{mode_label} missed nested include FoundationModels error: {errs_inc}"
            )

        # 5c-mixed: Mixed nested `relativePaths` combinations with decoys + missing `optional: true` source.
        os.makedirs(os.path.join(td, "inner"))
        # Decoy at repo root (clean) vs actual violation at Config/Mixed.swift (outer=True, inner=False)
        with open(os.path.join(td, "Mixed.swift"), "w", encoding="utf-8") as fh:
            fh.write("import SwiftUI\nstruct RootDecoyClean {}\n")
        with open(os.path.join(td, "Config", "Mixed.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct DailyCoachView {}\n")
        with open(os.path.join(td, "inner", "Mixed.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct TrainingView {}\n")
        with open(os.path.join(td, "inner", "ios.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  BioCoachIOS:\n"
                "    sources:\n"
                "      - path: Mixed.swift\n"
                "      - path: MissingOptional.swift\n"
                "        optional: true\n"
            )
        # Case 1: outer relativePaths=true, inner relativePaths=false -> resolves to Config/Mixed.swift
        with open(os.path.join(td, "Config", "outer.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - path: inner/ios.yml\n    relativePaths: false\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "include:\n"
                "  - path: Config/outer.yml\n"
                "    relativePaths: true\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_m1, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert any("Config/Mixed.swift" in e and "DailyCoachView" in e for e in errs_m1), (
                f"{mode_label} (outer=True, inner=False) missed Config/Mixed.swift DailyCoachView: {errs_m1}"
            )
            assert any("Config/Mixed.swift" in e and "FoundationModels" in e for e in errs_m1), (
                f"{mode_label} (outer=True, inner=False) missed Config/Mixed.swift FoundationModels: {errs_m1}"
            )
            assert not any("MissingOptional.swift" in e for e in errs_m1), (
                f"{mode_label} falsely rejected missing optional: true source: {errs_m1}"
            )

        # Case 2: outer relativePaths=false, inner relativePaths=true -> resolves to inner/Mixed.swift
        with open(os.path.join(td, "Config", "outer.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - path: inner/ios.yml\n    relativePaths: true\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "include:\n"
                "  - path: Config/outer.yml\n"
                "    relativePaths: false\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_m2, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert any("inner/Mixed.swift" in e and "TrainingView" in e for e in errs_m2), (
                f"{mode_label} (outer=False, inner=True) missed inner/Mixed.swift TrainingView: {errs_m2}"
            )
            assert any("inner/Mixed.swift" in e and "FoundationModels" in e for e in errs_m2), (
                f"{mode_label} (outer=False, inner=True) missed inner/Mixed.swift FoundationModels: {errs_m2}"
            )
            assert not any("MissingOptional.swift" in e for e in errs_m2), (
                f"{mode_label} falsely rejected missing optional: true source: {errs_m2}"
            )

        # Case 3: Missing optional: true passes cleanly while missing required source still fails.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: MissingOptional.swift\n"
                "        optional: true\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_opt, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert errs_opt == [], f"{mode_label} should accept missing optional: true source: {errs_opt}"

        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: MissingRequired.swift\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_req, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert any("MissingRequired.swift" in e for e in errs_req), (
                f"{mode_label} should reject missing required source: {errs_req}"
            )

        # 5d: YAML fallback fails closed on targetTemplates when xcodegen CLI is unavailable.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targetTemplates:\n"
                "  BaseIOS:\n"
                "    sources: [Apps/BioCoachIOS/Single.swift]\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    templates: [BaseIOS]\n"
            )
        try:
            parse_project_target_sources(os.path.join(td, "project.yml"), use_xcodegen=False)
            raise AssertionError("Expected YAML fallback to fail closed on targetTemplates")
        except RuntimeError:
            pass

    print("Architecture linter self-tests passed (5/5 suites).")


if cli_args == ["--verify"]:
    run_self_tests()
    sys.exit(0)
elif cli_args:
    sys.stderr.write(f"Unknown arguments: {' '.join(cli_args)} (expected none or --verify)\n")
    sys.exit(2)

errors, module_count = check_repository(repo_root, check_git_tracked=True)
if errors:
    for err in errors:
        sys.stderr.write(f"ARCH ERROR: {err}\n")
    sys.stderr.write(f"Architecture check failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print(f"Architecture and monorepo DAG verified ({module_count} modules, 0 cycles, 0 violations).")
PY
