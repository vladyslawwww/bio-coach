#!/usr/bin/env bash
# Deterministic Dependency & License Analyzer (runs locally in check.sh, lefthook, and CI).
# Audits:
# 1. Root LICENSE file presence and exact normalized canonical SPDX license text (MIT).
# 2. SwiftPM Package.swift (comment/string/interpolation/raw-string/nested-paren aware) + strict Package.resolved schema.
#    XcodeGen project.yml remote packages must be registered and pinned to a full commit revision.
# 3. Brewfile formulas, casks, and taps separated by kind (rejecting unsupported directives).
# 4. mise.toml tools mapping (standards-compliant TOML 1.0 via Python 3.11+ tomllib) against specs/license-policy.json.
# 5. GitHub Actions workflows parsed as real YAML (direct-child reusable workflows with on.workflow_call,
#    step-level local action metadata/Dockerfile checks, publisher allowlist, strict version/SHA pinning).
# Writes a machine-readable report to .build/reports/license-dep-report.json.
#
# Usage:
#   ./scripts/license-dep-audit.sh           (audit current repo)
#   ./scripts/license-dep-audit.sh --verify  (run built-in self-tests)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

PYTHON_BIN=""
for candidate in \
    python3 python3.13 python3.12 python3.11 \
    /opt/homebrew/bin/python3 /opt/homebrew/bin/python3.13 /opt/homebrew/bin/python3.12 /opt/homebrew/bin/python3.11 \
    /opt/homebrew/opt/python@3.13/bin/python3.13 /usr/local/opt/python@3.13/bin/python3.13 \
    /usr/local/bin/python3 /usr/local/bin/python3.13; do
    if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c 'import tomllib' >/dev/null 2>&1; then
        PYTHON_BIN="$candidate"
        break
    fi
done
if [[ -z "$PYTHON_BIN" ]]; then
    echo "ERROR: Python 3.11+ with stdlib tomllib is required for TOML 1.0 auditing." >&2
    exit 1
fi

"$PYTHON_BIN" - "$REPO_ROOT" "${1:-}" <<'PY'
from __future__ import annotations
import json
import os
import re
import subprocess
import sys
import tempfile
import tomllib

repo_root = sys.argv[1]
mode = sys.argv[2]

MIT_CANONICAL_BODY = (
    "Permission is hereby granted, free of charge, to any person obtaining a copy "
    "of this software and associated documentation files (the \"Software\"), to deal "
    "in the Software without restriction, including without limitation the rights "
    "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell "
    "copies of the Software, and to permit persons to whom the Software is "
    "furnished to do so, subject to the following conditions: "
    "The above copyright notice and this permission notice shall be included in all "
    "copies or substantial portions of the Software. "
    "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR "
    "IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, "
    "FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE "
    "AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER "
    "LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, "
    "OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE "
    "SOFTWARE."
)
MIT_COPYRIGHT_RE = re.compile(r"^Copyright\s+\(c\)\s+[0-9]{4}(?:-[0-9]{4})?\s+\S.*$")

SWIFT_PACKAGE_AT_RE = re.compile(r"\.\s*package\s*\(")
SWIFT_STRING_ARG_RE = re.compile(
    r'(url|path|id)\s*:\s*(?:(#+)"""(.*?)"""\2|(#+)"(.*?)"\4|"""(.*?)"""|"((?:[^"\\]|\\.)*)")',
    flags=re.DOTALL,
)
BREW_DIRECTIVE_RE = re.compile(
    r"""^\s*(brew|cask|tap)(?:\s+(['"])([^'"]+)\2(?:\s*,[^#]*)?|\s*\(\s*(['"])([^'"]+)\4(?:\s*,[^)#]*)?\s*\))\s*(?:#.*)?$"""
)
PINNED_REF_RE = re.compile(
    r"^(?:v(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){0,2}|[0-9a-f]{40})$",
    re.ASCII,
)
FLOATING_REFS = {"main", "master", "head", "latest", "develop", "dev"}


def normalize_ws(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def is_bare_regex_start(source: str, idx: int) -> bool:
    """Detect Swift SE-0354 bare-slash regex literal `/.../` (not comment, not division)."""
    n = len(source)
    if idx >= n or source[idx] != "/":
        return False
    if idx + 1 >= n or source[idx + 1] in ("/", "*", " ", "\t", "\n", "\r"):
        return False
    # Look back past horizontal whitespace for the previous non-whitespace token.
    p = idx - 1
    while p >= 0 and source[p] in (" ", "\t"):
        p -= 1
    if p < 0:
        return True
    prev = source[p]
    if prev in ("=", "(", "[", "{", ",", ":", ";", "?", "!", "&", "|", "+", "-", "*", "%", "<", ">", "^", "~", "\n", "\r"):
        return True
    # Keyword like `return /.../` or `try /.../`.
    if prev.isalnum() or prev == "_":
        q = p
        while q >= 0 and (source[q].isalnum() or source[q] == "_"):
            q -= 1
        word = source[q + 1 : p + 1]
        if word in (
            "return", "try", "await", "throw", "case", "in", "is", "as", "where",
            "if", "while", "guard", "switch", "else", "yield", "consume", "borrow",
        ):
            return True
    return False


def advance_swift_regex(source: str, idx: int) -> int | None:
    """If a Swift extended (#/.../#) or bare-slash (/.../) regex literal starts at idx, return index after it."""
    n = len(source)
    hashes = 0
    j = idx
    while j < n and source[j] == "#":
        hashes += 1
        j += 1
    if hashes > 0:
        if j >= n or source[j] != "/":
            return None
        close_delim = "/" + ("#" * hashes)
        i = j + 1
        while i < n:
            if source[i] == "\\" and i + 1 < n:
                i += 2
                continue
            if source.startswith(close_delim, i):
                return i + len(close_delim)
            i += 1
        return n
    if not is_bare_regex_start(source, idx):
        return None
    i = idx + 1
    in_class = False
    while i < n:
        ch = source[i]
        if ch in ("\n", "\r"):
            return None
        if ch == "\\" and i + 1 < n:
            i += 2
            continue
        if ch == "[":
            in_class = True
        elif ch == "]" and in_class:
            in_class = False
        elif ch == "/" and not in_class:
            return i + 1
        i += 1
    return None


def advance_swift_interpolation(source: str, idx: int) -> int:
    """Given idx right after '(' of a Swift string interpolation, return index after matching ')'."""
    n = len(source)
    depth = 1
    i = idx
    while i < n and depth > 0:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            bdepth = 1
            i += 2
            while i < n and bdepth > 0:
                if source[i] == "/" and i + 1 < n and source[i + 1] == "*":
                    bdepth += 1
                    i += 2
                elif source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    bdepth -= 1
                    i += 2
                else:
                    i += 1
            continue
        nested_str = advance_swift_string(source, i)
        if nested_str is not None:
            i = nested_str
            continue
        nested_rx = advance_swift_regex(source, i)
        if nested_rx is not None:
            i = nested_rx
            continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        i += 1
    return i


def advance_swift_string(source: str, idx: int) -> int | None:
    """If a Swift regular, multiline, or raw string literal starts at idx, return index after closing delimiter."""
    n = len(source)
    hashes = 0
    j = idx
    while j < n and source[j] == "#":
        hashes += 1
        j += 1
    if j >= n or source[j] != '"':
        return None
    is_multi = source[j : j + 3] == '"""'
    open_len = 3 if is_multi else 1
    close_delim = ('"""' if is_multi else '"') + ("#" * hashes)
    interp_opener = "\\" + ("#" * hashes) + "("
    escape_prefix = "\\" + ("#" * hashes)
    i = j + open_len
    while i < n:
        if source.startswith(interp_opener, i):
            i = advance_swift_interpolation(source, i + len(interp_opener))
            continue
        if source.startswith(escape_prefix, i) and i + len(escape_prefix) < n:
            i = min(n, i + len(escape_prefix) + 1)
            continue
        if source.startswith(close_delim, i):
            return i + len(close_delim)
        i += 1
    return n


def strip_swift_comments(source: str) -> str:
    """Strip Swift // and nested /* */ comments while preserving regular, multiline, interpolated, and raw strings."""
    out: list[str] = []
    i = 0
    n = len(source)
    block_depth = 0
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if block_depth > 0:
            if ch == "/" and nxt == "*":
                block_depth += 1
                i += 2
            elif ch == "*" and nxt == "/":
                block_depth -= 1
                i += 2
            else:
                out.append("\n" if ch == "\n" else " ")
                i += 1
            continue
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            block_depth = 1
            out.append(" ")
            i += 2
            continue
        str_end = advance_swift_string(source, i)
        if str_end is not None:
            out.append(source[i:str_end])
            i = str_end
            continue
        rx_end = advance_swift_regex(source, i)
        if rx_end is not None:
            out.append(source[i:rx_end])
            i = rx_end
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def iter_swift_package_blocks(cleaned_swift: str) -> list[str]:
    """Extract balanced-parenthesis argument blocks for .package(...) calls strictly outside string literals."""
    blocks: list[str] = []
    i = 0
    n = len(cleaned_swift)
    while i < n:
        str_end = advance_swift_string(cleaned_swift, i)
        if str_end is not None:
            i = str_end
            continue
        rx_end = advance_swift_regex(cleaned_swift, i)
        if rx_end is not None:
            i = rx_end
            continue
        if cleaned_swift[i] == ".":
            m = SWIFT_PACKAGE_AT_RE.match(cleaned_swift, i)
            if m:
                start = m.end()
                depth = 1
                k = start
                while k < n and depth > 0:
                    inner_str = advance_swift_string(cleaned_swift, k)
                    if inner_str is not None:
                        k = inner_str
                        continue
                    inner_rx = advance_swift_regex(cleaned_swift, k)
                    if inner_rx is not None:
                        k = inner_rx
                        continue
                    if cleaned_swift[k] == "(":
                        depth += 1
                    elif cleaned_swift[k] == ")":
                        depth -= 1
                        if depth == 0:
                            blocks.append(cleaned_swift[start:k])
                            k += 1
                            break
                    k += 1
                i = k
                continue
        i += 1
    return blocks


def extract_swift_package_args(arg_block: str) -> dict[str, str]:
    found: dict[str, str] = {}
    for m in SWIFT_STRING_ARG_RE.finditer(arg_block):
        key = m.group(1)
        val = next(
            (g for g in (m.group(3), m.group(5), m.group(6), m.group(7)) if g is not None),
            "",
        )
        if key not in found:
            found[key] = val.strip()
    return found


def parse_mise_tools(toml_path: str) -> list[str]:
    """Parse mise.toml via stdlib tomllib (TOML 1.0) and return sorted tool keys from [tools]."""
    with open(toml_path, "rb") as fh:
        data = tomllib.load(fh)
    tools_obj = data.get("tools")
    if isinstance(tools_obj, dict):
        return sorted(str(k) for k in tools_obj.keys())
    return []


def load_yaml_via_ruby(path: str) -> object:
    proc = subprocess.run(
        [
            "ruby",
            "-rdate",
            "-ryaml",
            "-rjson",
            "-e",
            "data = YAML.safe_load(File.read(ARGV[0]), permitted_classes: [Date, Time, Symbol], aliases: true); puts JSON.generate(data)",
            path,
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise ValueError(proc.stderr.strip() or f"Failed to parse YAML {path}")
    return json.loads(proc.stdout)


def workflow_supports_workflow_call(doc: object) -> bool:
    if not isinstance(doc, dict):
        return False
    # Ruby YAML 1.1 Psych parses unquoted `on:` as boolean `true` -> JSON key `"true"`.
    triggers = doc.get("on") if "on" in doc else doc.get("true")
    if isinstance(triggers, str):
        return triggers.strip() == "workflow_call"
    if isinstance(triggers, list):
        return any(isinstance(item, str) and item.strip() == "workflow_call" for item in triggers)
    if isinstance(triggers, dict):
        return "workflow_call" in triggers
    return False


def validate_spdx(
    license_id: str,
    allowed: set[str],
    denied_prefixes: list[str],
    context: str,
    errors: list[str],
) -> None:
    upper = license_id.strip().upper()
    for prefix in denied_prefixes:
        if upper == prefix.upper() or upper.startswith(prefix.upper() + "-"):
            errors.append(f"{context}: denied license '{license_id}' matches blocked prefix '{prefix}'.")
            return
    if license_id not in allowed:
        errors.append(f"{context}: license '{license_id}' is not in allowedSpdxLicenses.")


def audit_project_packages(root: str, approved: dict[str, dict], errors: list[str]) -> list[dict]:
    """Remote packages in project.yml must be registered in the policy and pinned to one commit."""
    path = os.path.join(root, "project.yml")
    if not os.path.isfile(path):
        return []
    try:
        doc = load_yaml_via_ruby(path)
    except ValueError as exc:
        errors.append(f"project.yml: invalid YAML ({exc}).")
        return []
    packages = doc.get("packages") if isinstance(doc, dict) else None
    found: list[dict] = []
    for name, spec in (packages or {}).items():
        if isinstance(spec, dict) and "path" in spec and not {"url", "github"} & set(spec):
            continue
        url = str(spec.get("url", "")) if isinstance(spec, dict) else ""
        entry = approved.get(url)
        if entry is None:
            errors.append(f"project.yml: unapproved package '{name}' ({url or 'no url'}).")
        if not re.fullmatch(r"[0-9a-f]{40}", str(spec.get("revision", "")) if isinstance(spec, dict) else ""):
            errors.append(f"project.yml: package '{name}' must pin a full 40-character 'revision'.")
        found.append({"id": url, "license": str((entry or {}).get("license", "UNAPPROVED"))})
    return found


def audit_repo(root: str, write_report: bool = True) -> dict:
    errors: list[str] = []
    policy_path = os.path.join(root, "specs", "license-policy.json")
    if not os.path.isfile(policy_path):
        return {
            "passed": False,
            "violations": ["Missing specs/license-policy.json"],
        }

    with open(policy_path, "r", encoding="utf-8") as fh:
        policy = json.load(fh)

    project_license = str(policy.get("projectLicense", "")).strip()
    allowed_spdx = set(policy.get("allowedSpdxLicenses", []))
    denied_prefixes = [str(p) for p in policy.get("deniedSpdxPrefixes", [])]
    allowed_swift: dict[str, dict] = policy.get("swiftPackages", {})
    allowed_brew: dict[str, dict] = policy.get("brewFormulas", {})
    allowed_casks: dict[str, dict] = policy.get("brewCasks", {})
    allowed_taps = set(policy.get("allowedBrewTaps", []))
    allowed_mise: dict[str, dict] = policy.get("miseTools", {})
    allowed_owners = set(policy.get("allowedWorkflowActionOwners", []))

    validate_spdx(project_license, allowed_spdx, denied_prefixes, "specs/license-policy.json projectLicense", errors)

    # 1. Root LICENSE file verification (complete normalized text).
    license_path = os.path.join(root, "LICENSE")
    license_verified = False
    if not os.path.isfile(license_path):
        errors.append("Missing root LICENSE file.")
    else:
        with open(license_path, "r", encoding="utf-8") as fh:
            lic_text = fh.read()
        if project_license == "MIT":
            non_empty_lines = [ln.strip() for ln in lic_text.splitlines() if ln.strip()]
            has_header = len(non_empty_lines) >= 3 and non_empty_lines[0] == "MIT License"
            has_copyright = (
                len(non_empty_lines) >= 3
                and bool(MIT_COPYRIGHT_RE.fullmatch(non_empty_lines[1]))
            )
            body_text = normalize_ws(" ".join(non_empty_lines[2:])) if len(non_empty_lines) >= 3 else ""
            if not (has_header and has_copyright and body_text == MIT_CANONICAL_BODY):
                errors.append(
                    "LICENSE file must contain ONLY the exact canonical MIT License text "
                    "(MIT License header, Copyright line, and all three MIT paragraphs with no extra text)."
                )
            else:
                license_verified = True
        else:
            errors.append(
                f"Unsupported projectLicense '{project_license}' for root LICENSE verification "
                "(supported: MIT)."
            )

    # 2. SwiftPM dependency & license verification (Package.swift + strict Package.resolved).
    swift_deps_found: list[dict] = []
    pkg_swift = os.path.join(root, "Package.swift")
    if not os.path.isfile(pkg_swift):
        errors.append("Missing Package.swift.")
    else:
        with open(pkg_swift, "r", encoding="utf-8") as fh:
            cleaned_swift = strip_swift_comments(fh.read())
        for arg_block in iter_swift_package_blocks(cleaned_swift):
            args = extract_swift_package_args(arg_block)
            if "path" in args and "url" not in args and "id" not in args:
                continue
            ident = args.get("url") or args.get("id")
            if not ident:
                errors.append("Package.swift: external .package(...) entry missing explicit url or id.")
                continue
            entry = allowed_swift.get(ident)
            if entry is None:
                errors.append(
                    f"Package.swift: unapproved third-party SwiftPM dependency '{ident}' "
                    "(record an ADR and add verified SPDX license to specs/license-policy.json)."
                )
                swift_deps_found.append({"id": ident, "license": "UNAPPROVED"})
            else:
                lic = str(entry.get("license", "UNKNOWN"))
                validate_spdx(lic, allowed_spdx, denied_prefixes, f"SwiftPM {ident}", errors)
                swift_deps_found.append({"id": ident, "license": lic})

    swift_deps_found.extend(audit_project_packages(root, allowed_swift, errors))

    pkg_resolved = os.path.join(root, "Package.resolved")
    if os.path.isfile(pkg_resolved):
        parsed_ok = True
        resolved: object = None
        try:
            with open(pkg_resolved, "r", encoding="utf-8") as fh:
                resolved = json.load(fh)
        except Exception as exc:
            errors.append(f"Package.resolved: invalid JSON ({exc}).")
            parsed_ok = False
        if parsed_ok:
            if not isinstance(resolved, dict):
                errors.append("Package.resolved: root value must be a JSON object.")
            else:
                ver = resolved.get("version")
                pins = None
                if type(ver) is not int or ver not in (1, 2, 3):
                    errors.append(f"Package.resolved: unsupported or non-integer schema version {ver!r}.")
                elif ver == 1:
                    obj = resolved.get("object")
                    if isinstance(obj, dict) and isinstance(obj.get("pins"), list):
                        pins = obj["pins"]
                    else:
                        errors.append("Package.resolved: v1 manifest missing valid 'object.pins' list.")
                else:
                    if isinstance(resolved.get("pins"), list):
                        pins = resolved["pins"]
                    else:
                        errors.append(f"Package.resolved: v{ver} manifest missing valid 'pins' list.")

                for idx, pin in enumerate(pins or []):
                    if not isinstance(pin, dict):
                        errors.append(f"Package.resolved: pin[{idx}] is not an object.")
                        continue
                    state = pin.get("state")
                    if not isinstance(state, dict) or not isinstance(state.get("revision"), str) or not state["revision"].strip():
                        errors.append(f"Package.resolved: pin[{idx}] missing valid 'state.revision'.")
                    if ver == 1:
                        loc = pin.get("repositoryURL")
                        if not isinstance(loc, str) or not loc.strip():
                            errors.append(f"Package.resolved: v1 pin[{idx}] missing string 'repositoryURL'.")
                            continue
                    else:
                        identity = pin.get("identity")
                        if not isinstance(identity, str) or not identity.strip():
                            errors.append(f"Package.resolved: v{ver} pin[{idx}] missing string 'identity'.")
                        loc = pin.get("location")
                        if not isinstance(loc, str) or not loc.strip():
                            errors.append(f"Package.resolved: v{ver} pin[{idx}] missing string 'location'.")
                            continue
                    loc = loc.strip()
                    if loc not in allowed_swift:
                        errors.append(f"Package.resolved: unapproved pinned dependency '{loc}'.")
                    else:
                        lic = str(allowed_swift[loc].get("license", "UNKNOWN"))
                        validate_spdx(lic, allowed_spdx, denied_prefixes, f"Package.resolved {loc}", errors)

    # 3. Brewfile toolchain & license audit (strict by kind; reject unsupported directives).
    brew_found: list[dict] = []
    brewfile = os.path.join(root, "Brewfile")
    if not os.path.isfile(brewfile):
        errors.append("Missing Brewfile.")
    else:
        with open(brewfile, "r", encoding="utf-8") as fh:
            for lineno, line in enumerate(fh, start=1):
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue
                m = BREW_DIRECTIVE_RE.match(line)
                if not m:
                    errors.append(
                        f"Brewfile:{lineno}: unsupported or unparsed directive '{stripped}' "
                        "(only brew/cask/tap string declarations are permitted)."
                    )
                    continue
                kind = m.group(1)
                name = m.group(3) or m.group(5)
                if kind == "tap":
                    if name not in allowed_taps:
                        errors.append(f"Brewfile:{lineno}: unapproved Homebrew tap '{name}'.")
                    continue
                table = allowed_brew if kind == "brew" else allowed_casks
                policy_key = "brewFormulas" if kind == "brew" else "brewCasks"
                entry = table.get(name)
                if entry is None:
                    errors.append(
                        f"Brewfile:{lineno}: unapproved Homebrew {kind} '{name}' "
                        f"(add verified SPDX license to specs/license-policy.json {policy_key})."
                    )
                    brew_found.append({"kind": kind, "name": name, "license": "UNAPPROVED"})
                else:
                    lic = str(entry.get("license", "UNKNOWN"))
                    validate_spdx(lic, allowed_spdx, denied_prefixes, f"Brewfile {kind} {name}", errors)
                    brew_found.append({"kind": kind, "name": name, "license": lic})

    # 4. mise.toml [tools] license & allowlist audit (TOML 1.0 via tomllib).
    mise_found: list[dict] = []
    mise_path = os.path.join(root, "mise.toml")
    if os.path.isfile(mise_path):
        try:
            mise_tools = parse_mise_tools(mise_path)
        except Exception as exc:
            errors.append(f"mise.toml: invalid TOML ({exc}).")
            mise_tools = []
        for tool_name in mise_tools:
            entry = allowed_mise.get(tool_name)
            if entry is None:
                errors.append(
                    f"mise.toml: unapproved [tools] entry '{tool_name}' "
                    "(add verified SPDX license to specs/license-policy.json miseTools)."
                )
                mise_found.append({"name": tool_name, "license": "UNAPPROVED"})
            else:
                lic = str(entry.get("license", "UNKNOWN"))
                validate_spdx(lic, allowed_spdx, denied_prefixes, f"mise.toml {tool_name}", errors)
                mise_found.append({"name": tool_name, "license": lic})

    # 5. GitHub Actions workflow supply-chain & ref pinning audit (real YAML parser).
    workflow_actions: list[dict] = []
    wf_dir = os.path.join(root, ".github", "workflows")
    root_real = os.path.realpath(root)
    wf_dir_real = os.path.realpath(wf_dir)

    def check_uses_ref(rel_wf: str, location: str, call_site: str, raw_ref: object) -> None:
        if not isinstance(raw_ref, str) or not raw_ref.strip():
            errors.append(f"{rel_wf} ({location}): empty or non-string 'uses' value.")
            return
        ref = raw_ref.strip()
        if ref.startswith("./") or (call_site == "job" and ref.startswith("$/")):
            local_abs = os.path.realpath(os.path.join(root, ref[2:]))
            if not (local_abs == root_real or local_abs.startswith(root_real + os.sep)):
                errors.append(f"{rel_wf} ({location}): local uses '{ref}' escapes repository root.")
                return
            if call_site == "job":
                if (
                    not os.path.isfile(local_abs)
                    or os.path.dirname(local_abs) != wf_dir_real
                    or not local_abs.endswith((".yml", ".yaml"))
                ):
                    errors.append(
                        f"{rel_wf} ({location}): local reusable workflow '{ref}' must be a direct YAML file under .github/workflows/."
                    )
                    return
                try:
                    target_doc = load_yaml_via_ruby(local_abs)
                except ValueError as exc:
                    errors.append(f"{rel_wf} ({location}): failed to parse reusable workflow '{ref}' ({exc}).")
                    return
                if not workflow_supports_workflow_call(target_doc):
                    errors.append(
                        f"{rel_wf} ({location}): local reusable workflow '{ref}' must declare 'on.workflow_call'."
                    )
                    return
            else:
                if not os.path.isdir(local_abs):
                    errors.append(
                        f"{rel_wf} ({location}): local step action '{ref}' must point to an existing directory."
                    )
                    return
                has_metadata = any(
                    os.path.isfile(os.path.join(local_abs, candidate))
                    for candidate in ("action.yml", "action.yaml", "Dockerfile")
                )
                if not has_metadata:
                    errors.append(
                        f"{rel_wf} ({location}): local step action directory '{ref}' missing action.yml, action.yaml, or Dockerfile."
                    )
                    return
            workflow_actions.append({"workflow": rel_wf, "uses": ref, "kind": "local"})
            return
        if "@" not in ref:
            errors.append(f"{rel_wf} ({location}): action '{ref}' must pin an immutable version tag or SHA.")
            return
        action_name, version_ref = ref.rsplit("@", 1)
        owner = action_name.split("/", 1)[0]
        if owner not in allowed_owners:
            errors.append(f"{rel_wf} ({location}): unapproved GitHub Action owner '{owner}' in '{ref}'.")
        if version_ref.lower() in FLOATING_REFS or not PINNED_REF_RE.fullmatch(version_ref):
            errors.append(
                f"{rel_wf} ({location}): action '{ref}' uses floating or non-pinned ref '@{version_ref}'."
            )
        workflow_actions.append(
            {"workflow": rel_wf, "uses": ref, "owner": owner, "ref": version_ref, "kind": "external"}
        )

    if os.path.isdir(wf_dir):
        for fname in sorted(os.listdir(wf_dir)):
            if not fname.endswith((".yml", ".yaml")):
                continue
            rel = os.path.join(".github", "workflows", fname)
            full_path = os.path.join(wf_dir, fname)
            try:
                doc = load_yaml_via_ruby(full_path)
            except ValueError as exc:
                errors.append(f"{rel}: YAML parse error ({exc}).")
                continue
            if not isinstance(doc, dict):
                errors.append(f"{rel}: workflow root must be a YAML mapping.")
                continue
            jobs = doc.get("jobs")
            if not isinstance(jobs, dict):
                continue
            for job_id, job_def in jobs.items():
                if not isinstance(job_def, dict):
                    continue
                if "uses" in job_def:
                    check_uses_ref(rel, f"job:{job_id}", "job", job_def["uses"])
                steps = job_def.get("steps")
                if isinstance(steps, list):
                    for idx, step in enumerate(steps):
                        if isinstance(step, dict) and "uses" in step:
                            check_uses_ref(rel, f"job:{job_id}.steps[{idx}]", "step", step["uses"])

    # Validate policy entries themselves even if unused so denied licenses cannot sit dormant.
    for url, meta in allowed_swift.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy swiftPackages[{url}]", errors)
    for name, meta in allowed_brew.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy brewFormulas[{name}]", errors)
    for name, meta in allowed_casks.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy brewCasks[{name}]", errors)
    for name, meta in allowed_mise.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy miseTools[{name}]", errors)

    report = {
        "projectLicense": project_license,
        "licenseFileVerified": license_verified,
        "swiftThirdPartyDependencies": swift_deps_found,
        "brewTools": brew_found,
        "miseTools": mise_found,
        "workflowActionReferences": len(workflow_actions),
        "violations": errors,
        "passed": len(errors) == 0,
    }

    if write_report:
        report_dir = os.path.join(root, ".build", "reports")
        os.makedirs(report_dir, exist_ok=True)
        with open(os.path.join(report_dir, "license-dep-report.json"), "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)

    return report


def run_self_tests() -> None:
    full_mit = f"MIT License\n\nCopyright (c) 2026 Test Owner\n\n{MIT_CANONICAL_BODY}\n"
    with tempfile.TemporaryDirectory() as td:
        os.makedirs(os.path.join(td, "specs"))
        os.makedirs(os.path.join(td, ".github", "workflows", "sub"))
        os.makedirs(os.path.join(td, ".github", "actions", "local-helper"))
        os.makedirs(os.path.join(td, ".github", "actions", "empty-dir"))
        with open(os.path.join(td, ".github", "actions", "local-helper", "action.yml"), "w", encoding="utf-8") as fh:
            fh.write("name: local\nruns:\n  using: composite\n  steps: []\n")
        with open(os.path.join(td, ".github", "workflows", "reusable-ok.yml"), "w", encoding="utf-8") as fh:
            fh.write("on:\n  workflow_call:\njobs:\n  sub:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@v4\n")
        with open(os.path.join(td, ".github", "workflows", "push-only.yml"), "w", encoding="utf-8") as fh:
            fh.write("on:\n  push:\njobs:\n  sub:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@v4\n")
        with open(os.path.join(td, ".github", "workflows", "sub", "nested.yml"), "w", encoding="utf-8") as fh:
            fh.write("on:\n  workflow_call:\njobs:\n  sub:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@v4\n")

        base_policy = {
            "schemaVersion": 1,
            "projectLicense": "MIT",
            "allowedSpdxLicenses": ["MIT", "Apache-2.0"],
            "deniedSpdxPrefixes": ["GPL", "AGPL", "LGPL", "UNKNOWN"],
            "swiftPackages": {},
            "brewFormulas": {"gh": {"license": "MIT"}},
            "brewCasks": {},
            "allowedBrewTaps": [],
            "miseTools": {},
            "allowedWorkflowActionOwners": ["actions"],
        }

        def write_base() -> None:
            p = os.path.join(td, "Package.resolved")
            if os.path.exists(p):
                os.remove(p)
            with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
                json.dump(base_policy, fh)
            with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
                fh.write(full_mit)
            with open(os.path.join(td, "Package.swift"), "w", encoding="utf-8") as fh:
                fh.write(
                    '// swift-tools-version: 6.0\n'
                    'import PackageDescription\n'
                    '// .package(url: "https://example.com/commented.git", from: "1.0.0")\n'
                    'let docNote = ".package(url: \\"https://example.com/in-string.git\\", from: \\"1.0.0\\")"\n'
                    'let interpNote = "Example: \\("nested") .package(from: \\"1.0.0\\")"\n'
                    'let regexNote = #/[.]package(from: 1) .package(from: 2)/#\n'
                    'let _ = { if /.package(from: 1)/ is Any {} }\n'
                    'let package = Package(name: "Test", targets: [])\n'
                )
            with open(os.path.join(td, "Brewfile"), "w", encoding="utf-8") as fh:
                fh.write('brew "gh"   # inline spaced comment\nbrew("gh")   \n')
            with open(os.path.join(td, "mise.toml"), "w", encoding="utf-8") as fh:
                fh.write('[tasks.check]\nrun = """\n[tools]\nfake = "1"\n"""\n')
            with open(os.path.join(td, ".github", "workflows", "ci.yml"), "w", encoding="utf-8") as fh:
                fh.write(
                    "on: push\n"
                    "jobs:\n"
                    "  call-ok:\n"
                    "    uses: ./.github/workflows/reusable-ok.yml\n"
                    "  call-dollar:\n"
                    "    uses: $/.github/workflows/reusable-ok.yml\n"
                    "  t:\n"
                    "    steps:\n"
                    "      - uses: actions/checkout@v4\n"
                    "      - uses: ./.github/actions/local-helper\n"
                    "      - run: |\n"
                    "          echo 'uses: fake/ignored@main'\n"
                )

        # 1. Clean baseline passes (interpolated Swift string, multiline TOML string with [tools], direct reusable workflow).
        write_base()
        res = audit_repo(td, write_report=False)
        assert res["passed"] is True and len(res["swiftThirdPartyDependencies"]) == 0 and len(res["miseTools"]) == 0, res

        # 2. Truncated MIT stub, MIT with extra disclaimer text, and mismatched projectLicense all fail closed.
        with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
            fh.write("MIT License\nPermission is hereby granted, free of charge\n")
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("exact canonical MIT" in e for e in res["violations"]), res

        with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
            fh.write("MIT License - NOT MIT\n\nCopyright (c) 2026 Test Owner\n\n" + MIT_CANONICAL_BODY + "\n")
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and res["licenseFileVerified"] is False, res

        with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
            fh.write("MIT License\n\nThis software is NOT MIT licensed.\n\nCopyright (c) 2026 Test Owner\n\n" + MIT_CANONICAL_BODY + "\n")
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and res["licenseFileVerified"] is False, res

        with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
            fh.write(full_mit + "\nAdditional non-MIT restriction.\n")
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and res["licenseFileVerified"] is False, res
        write_base()

        mismatch_lic_policy = dict(base_policy)
        mismatch_lic_policy["allowedSpdxLicenses"] = ["MIT", "Apache-2.0", "Python-2.0"]
        mismatch_lic_policy["projectLicense"] = "Python-2.0"
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(mismatch_lic_policy, fh)
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and res["licenseFileVerified"] is False, res
        write_base()

        # 3. SwiftPM dot-comment-package, bare-slash regex with quote before .package, raw-string URL, + strict Package.resolved.
        with open(os.path.join(td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                'let bareRx = /a"b/\n'
                'let package = Package(dependencies: [. /* sneaky */ package(url: #"https://github.com/org/lib.git"#, from: "1.0.0")])\n'
            )
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("unapproved third-party SwiftPM" in e for e in res["violations"]), res

        ok_swift_policy = dict(base_policy)
        ok_swift_policy["swiftPackages"] = {"https://github.com/org/lib.git": {"license": "MIT"}}
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(ok_swift_policy, fh)
        res = audit_repo(td, write_report=False)
        assert res["passed"] is True and len(res["swiftThirdPartyDependencies"]) == 1, res

        # Valid v3 Package.resolved passes; invalid roots/versions/states fail.
        with open(os.path.join(td, "Package.resolved"), "w", encoding="utf-8") as fh:
            json.dump(
                {
                    "version": 3,
                    "pins": [
                        {
                            "identity": "lib",
                            "kind": "remoteSourceControl",
                            "location": "https://github.com/org/lib.git",
                            "state": {"revision": "abc123", "version": "1.0.0"},
                        }
                    ],
                },
                fh,
            )
        res = audit_repo(td, write_report=False)
        assert res["passed"] is True, res

        for bad_resolved in (
            None,
            {"version": True, "pins": []},
            {"version": 3},
            {"version": 3, "pins": [{"identity": "lib", "location": "https://github.com/org/lib.git"}]},
        ):
            with open(os.path.join(td, "Package.resolved"), "w", encoding="utf-8") as fh:
                json.dump(bad_resolved, fh)
            res = audit_repo(td, write_report=False)
            assert res["passed"] is False, f"Expected Package.resolved {bad_resolved!r} to fail"
        write_base()

        # 4. Copyleft license in policy fails closed.
        bad_policy = dict(base_policy)
        bad_policy["swiftPackages"] = {"https://github.com/org/gpl.git": {"license": "GPL-3.0-only"}}
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(bad_policy, fh)
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("denied license" in e for e in res["violations"]), res
        write_base()

        # 5. Brewfile kind separation + unsupported directive rejected.
        with open(os.path.join(td, "Brewfile"), "w", encoding="utf-8") as fh:
            fh.write('cask "gh"\nmas "Xcode", id: 497799835\n')
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and len(res["violations"]) == 2, res
        write_base()

        # 6. TOML 1.0 mise.toml tools checks: plain, Unicode-escaped quoted header, inline table, dotted key.
        for mise_cfg in (
            '[tools]\nnode = "22"\n',
            '["\\u0074ools"]\n"node" = "22"\n',
            'tools = { node = "22" }\n',
            'tools.node = "22"\n',
        ):
            with open(os.path.join(td, "mise.toml"), "w", encoding="utf-8") as fh:
                fh.write(mise_cfg)
            res = audit_repo(td, write_report=False)
            assert res["passed"] is False and any("mise.toml: unapproved" in e for e in res["violations"]), (mise_cfg, res)
        ok_mise_policy = dict(base_policy)
        ok_mise_policy["miseTools"] = {"node": {"license": "MIT"}}
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(ok_mise_policy, fh)
        res = audit_repo(td, write_report=False)
        assert res["passed"] is True and len(res["miseTools"]) == 1, res
        write_base()

        # 7. Flow-style unapproved action, empty local action dir, subdirectory workflow, and push-only workflow all fail.
        with open(os.path.join(td, ".github", "workflows", "ci.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "on: push\n"
                "jobs:\n"
                "  bad-nested:\n"
                "    uses: ./.github/workflows/sub/nested.yml\n"
                "  bad-trigger:\n"
                "    uses: ./.github/workflows/push-only.yml\n"
                "  t:\n"
                "    steps:\n"
                '      - {"uses": "random-org/steal@main"}\n'
                "      - uses: ./.github/actions/empty-dir\n"
            )
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and len(res["violations"]) == 5, res

        write_base()

        # 8. project.yml packages: local paths pass, remote ones need approval and a full commit pin.
        lib = "https://github.com/org/lib"
        ok_project_policy = dict(base_policy)
        ok_project_policy["swiftPackages"] = {lib: {"license": "MIT"}}
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(ok_project_policy, fh)
        pin = f"revision: {'a' * 40}"
        for package, violations in (
            ("path: .", 0),
            (f"url: {lib}, {pin}", 0),
            (f"url: {lib}, from: 1.0.0", 1),
            (f"url: {lib}, revision: main", 1),
            (f"url: https://github.com/org/other, {pin}", 1),
            (f"github: org/lib, {pin}", 1),
        ):
            with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
                fh.write("packages:\n  Lib:\n    " + package.replace(", ", "\n    ") + "\n")
            res = audit_repo(td, write_report=False)
            assert len(res["violations"]) == violations, (package, res)

    print("Dependency and license analyzer self-tests passed (8/8 suites).")


if mode == "--verify":
    run_self_tests()
    sys.exit(0)
if mode and mode != "--audit":
    sys.stderr.write(f"Unknown option: {mode} (expected --verify or no args)\n")
    sys.exit(2)

result = audit_repo(repo_root, write_report=True)
if not result["passed"]:
    for err in result["violations"]:
        sys.stderr.write(f"LICENSE-DEP ERROR: {err}\n")
    sys.stderr.write(f"Dependency & license audit failed with {len(result['violations'])} violation(s).\n")
    sys.exit(1)

print(
    f"Dependency & license audit passed "
    f"(LICENSE={result['projectLicense']}, "
    f"SwiftPM 3rd-party={len(result['swiftThirdPartyDependencies'])}, "
    f"Brewfile tools={len(result['brewTools'])}, "
    f"mise tools={len(result['miseTools'])}, "
    f"workflow actions={result['workflowActionReferences']}, 0 violations)."
)
PY
