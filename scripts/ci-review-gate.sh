#!/usr/bin/env bash
# Shared CI helper for cross-model review verification, nightly PR merging, and
# CHANGELOG.md unreleased notes extraction. Keeps GitHub Actions workflows free
# of fragile inline heredocs and allows deterministic local testing.
set -euo pipefail

mode="${1:-}"
shift || true

python3 -c '
from __future__ import annotations
import contextlib
import io
import json
import re
import subprocess
import sys

APPROVE_RE = re.compile(r"^VERDICT:\s*APPROVE\b", re.MULTILINE)
CHANGES_RE = re.compile(r"^VERDICT:\s*CHANGES_REQUESTED\b", re.MULTILINE)
MODEL_LINE_RE = re.compile(r"^Agent-Model:\s*([A-Za-z0-9_./-]+)", re.MULTILINE)
VERDICT_MODEL_RE = re.compile(
    r"^VERDICT:\s*(?:APPROVE|CHANGES_REQUESTED)\s*\([^)]*\bmodel:\s*([A-Za-z0-9_./-]+)",
    re.MULTILINE,
)
FRESH_CONTEXT_RE = re.compile(r"^Review-Context:[ \t]*fresh-subagent[ \t]*\r?$", re.MULTILINE)
PROVIDER_ENTRY = r"(?!(?:provider|none|n/a)\b)[A-Za-z][\w ./-]*\([^()<>\r\n]*\w[^()<>\r\n]*\)"
UNAVAILABLE_RE = re.compile(
    rf"^Unavailable-Providers:[ \t]*{PROVIDER_ENTRY}(?:,[ \t]*{PROVIDER_ENTRY})*[ \t]*\r?$",
    re.MULTILINE | re.IGNORECASE,
)
AUTHOR_MODEL_RE = re.compile(r"^Agent-Model:\s*([A-Za-z0-9_./-]+)", re.MULTILINE)


def is_declared_fallback(body: str) -> bool:
    """ADR-0006: a fresh-context subagent may review when no other provider has capacity."""
    return bool(FRESH_CONTEXT_RE.search(body) and UNAVAILABLE_RE.search(body))


def parse_reviews(raw: str) -> list[dict]:
    try:
        data = json.loads(raw)
    except Exception as exc:
        sys.stderr.write(f"ERROR: Failed to parse reviews JSON: {exc}\n")
        sys.exit(1)
    if not isinstance(data, list):
        sys.stderr.write("ERROR: Expected JSON array of pull request reviews.\n")
        sys.exit(1)
    flattened: list[dict] = []
    for item in data:
        if isinstance(item, list):
            for sub in item:
                if not isinstance(sub, dict):
                    sys.stderr.write("ERROR: Expected review object inside paginated reviews array.\n")
                    sys.exit(1)
                flattened.append(sub)
        elif isinstance(item, dict):
            flattened.append(item)
        else:
            sys.stderr.write("ERROR: Expected review object in reviews array.\n")
            sys.exit(1)
    return flattened


def extract_reviewer_model(body: str) -> str:
    m = MODEL_LINE_RE.search(body)
    if m:
        return m.group(1)
    m2 = VERDICT_MODEL_RE.search(body)
    if m2:
        return m2.group(1)
    return ""


def active_reviews_for_head(reviews: list[dict], head_sha: str) -> list[dict]:
    active = [
        rev
        for rev in reviews
        if rev.get("commit_id") == head_sha and rev.get("state") != "DISMISSED"
    ]
    active.sort(key=lambda r: (str(r.get("submitted_at") or ""), int(r.get("id") or 0)))
    return active


def check_self_review(author_model: str, head_sha: str, reviews: list[dict]) -> None:
    for rev in active_reviews_for_head(reviews, head_sha):
        if str(rev.get("state") or "") not in {"APPROVED", "COMMENTED"}:
            continue
        body = rev.get("body") or ""
        if not APPROVE_RE.search(body):
            continue
        reviewer_model = extract_reviewer_model(body)
        if not reviewer_model:
            sys.stderr.write(
                f"ERROR: VERDICT: APPROVE on head {head_sha[:7]} is missing reviewer model metadata.\n"
            )
            sys.exit(1)
        if reviewer_model == author_model and not is_declared_fallback(body):
            sys.stderr.write(
                f"ERROR: Same-model self-review forbidden on head {head_sha[:7]} "
                f"(author={author_model}, reviewer={reviewer_model}).\n"
            )
            sys.exit(1)


def has_valid_cross_model_approval(author_model: str, head_sha: str, reviews: list[dict]) -> tuple[bool, str]:
    active = active_reviews_for_head(reviews, head_sha)
    if not active:
        return False, f"no active reviews on head {head_sha[:7]}"

    latest_verdict = ""
    has_cross_model_approve = False
    for rev in active:
        state = str(rev.get("state") or "")
        body = rev.get("body") or ""
        if state == "CHANGES_REQUESTED":
            return False, f"active GitHub CHANGES_REQUESTED review on head {head_sha[:7]}"
        if state not in {"APPROVED", "COMMENTED"}:
            continue
        is_changes = bool(CHANGES_RE.search(body))
        is_approve = bool(APPROVE_RE.search(body))
        if is_changes:
            latest_verdict = "CHANGES_REQUESTED"
            has_cross_model_approve = False
            continue
        if is_approve:
            reviewer_model = extract_reviewer_model(body)
            if not reviewer_model or (reviewer_model == author_model and not is_declared_fallback(body)):
                rev_label = reviewer_model or "missing"
                return False, (
                    f"VERDICT: APPROVE on head {head_sha[:7]} is same-model or unsigned "
                    f"(author={author_model}, reviewer={rev_label})"
                )
            latest_verdict = "APPROVE"
            has_cross_model_approve = True

    if latest_verdict != "APPROVE" or not has_cross_model_approve:
        return False, f"no unblocked cross-model VERDICT: APPROVE on head {head_sha[:7]}"
    return True, "ok"


def merge_ready_prs(repo: str) -> None:
    prs_raw = subprocess.check_output(
        [
            "gh",
            "pr",
            "list",
            "--base",
            "develop",
            "--state",
            "open",
            "--json",
            "number,mergeStateStatus,isDraft,headRefOid,body",
        ],
        text=True,
    )
    prs = json.loads(prs_raw)
    if not isinstance(prs, list):
        sys.stderr.write("ERROR: Unexpected PR list payload from gh.\n")
        sys.exit(1)

    for pr in prs:
        if pr.get("isDraft") or pr.get("mergeStateStatus") != "CLEAN":
            continue
        num = pr["number"]
        head_sha = pr["headRefOid"]
        body = pr.get("body") or ""
        m_author = AUTHOR_MODEL_RE.search(body)
        author_model = m_author.group(1) if m_author else ""
        if not author_model:
            print(f"Skipping PR #{num}: missing Agent-Model signature.")
            continue
        rev_raw = subprocess.check_output(
            ["gh", "api", "--paginate", "--slurp", f"repos/{repo}/pulls/{num}/reviews"], text=True
        )
        reviews = parse_reviews(rev_raw)
        ok, reason = has_valid_cross_model_approval(author_model, head_sha, reviews)
        if not ok:
            print(f"Skipping PR #{num}: {reason}.")
            continue
        print(f"Merging verified PR #{num} (head {head_sha[:7]}) into develop...")
        subprocess.run(
            [
                "gh",
                "pr",
                "merge",
                str(num),
                "--squash",
                "--delete-branch",
                "--match-head-commit",
                head_sha,
            ],
            check=True,
        )


def extract_unreleased(changelog_path: str, out_path: str) -> None:
    with open(changelog_path, "r", encoding="utf-8") as fh:
        text = fh.read()
    m = re.search(
        r"^## \[Unreleased\][^\n]*\n(.*?)(?=^## \[|\Z)",
        text,
        flags=re.MULTILINE | re.DOTALL,
    )
    body = m.group(1).strip() if m else ""
    with open(out_path, "w", encoding="utf-8") as out:
        out.write(body + "\n" if body else "Value-first release notes pending in CHANGELOG.md.\n")


def verify() -> None:
    """Self-test: same-model approval passes only as a fully declared fallback."""
    fresh = "Review-Context: fresh-subagent"
    down = "Unavailable-Providers: codex (quota), antigravity (quota)"
    cases = [
        ("cross-model", ["Agent-Model: b"], True),
        ("same model", ["Agent-Model: a"], False),
        ("same model without provider list", ["Agent-Model: a", fresh], False),
        ("same model with empty provider list", ["Agent-Model: a", fresh, "Unavailable-Providers:", "x"], False),
        ("same model without fresh context", ["Agent-Model: a", down], False),
        ("same model with no unavailable provider", ["Agent-Model: a", fresh, "Unavailable-Providers: none"], False),
        ("same model with none (reason)", ["Agent-Model: a", fresh, "Unavailable-Providers: none (ok)"], False),
        ("same model with template text", ["Agent-Model: a", fresh, "Unavailable-Providers: <provider (reason), ...>"], False),
        ("same model with missing reason", ["Agent-Model: a", fresh, "Unavailable-Providers: codex"], False),
        ("declared fallback", ["Agent-Model: a", fresh, down], True),
        ("declared fallback with CRLF", ["Agent-Model: a\r", fresh + "\r", down + "\r"], True),
        ("unsigned fallback", [fresh, down], False),
    ]
    for name, lines, expected in cases:
        body = "\n".join(["VERDICT: APPROVE", *lines])
        reviews = [{"commit_id": "h", "state": "COMMENTED", "body": body}]
        approved, _ = has_valid_cross_model_approval("a", "h", reviews)
        try:
            with contextlib.redirect_stderr(io.StringIO()):
                check_self_review("a", "h", reviews)
            allowed = True
        except SystemExit:
            allowed = False
        if approved != expected or allowed != expected:
            sys.stderr.write(f"ERROR: review gate case failed: {name}\n")
            sys.exit(1)
    print(f"Review gate verified ({len(cases)} cases).")


mode = sys.argv[1] if len(sys.argv) > 1 else ""
args = sys.argv[2:]

if mode == "--verify":
    verify()
elif mode == "--check-self-review":
    if len(args) != 2:
        sys.stderr.write("Usage: ci-review-gate.sh --check-self-review <author_model> <head_sha>\n")
        sys.exit(2)
    reviews = parse_reviews(sys.stdin.read())
    check_self_review(args[0], args[1], reviews)
    print(f"Cross-model review integrity verified on head {args[1][:7]}.")
elif mode == "--require-cross-model-approval":
    if len(args) != 2:
        sys.stderr.write(
            "Usage: ci-review-gate.sh --require-cross-model-approval <author_model> <head_sha>\n"
        )
        sys.exit(2)
    reviews = parse_reviews(sys.stdin.read())
    ok, reason = has_valid_cross_model_approval(args[0], args[1], reviews)
    if not ok:
        sys.stderr.write(f"ERROR: {reason}\n")
        sys.exit(1)
    print(f"Cross-model VERDICT: APPROVE verified on head {args[1][:7]}.")
elif mode == "--merge-ready-prs":
    if len(args) != 1:
        sys.stderr.write("Usage: ci-review-gate.sh --merge-ready-prs <owner/repo>\n")
        sys.exit(2)
    merge_ready_prs(args[0])
elif mode == "--extract-unreleased":
    if len(args) != 2:
        sys.stderr.write("Usage: ci-review-gate.sh --extract-unreleased <changelog> <out_file>\n")
        sys.exit(2)
    extract_unreleased(args[0], args[1])
else:
    sys.stderr.write(f"ERROR: Unknown mode \"{mode}\"\n")
    sys.exit(2)
' "$mode" "$@"
