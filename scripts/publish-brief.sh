#!/usr/bin/env bash
# Validates single-file mobile-friendly HTML human briefs under docs/briefs/,
# rebuilds docs/briefs/index.html, and prints copiable GitHub Pages URLs.
#
# Usage:
#   ./scripts/publish-brief.sh                 (validate all briefs, rebuild index, print URLs)
#   ./scripts/publish-brief.sh --check         (validate without modifying index; fail on drift)
#   ./scripts/publish-brief.sh <slug>.html     (validate one brief and print its URL)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

PAGES_BASE="https://vladyslawwww.github.io/bio-coach/briefs"
BRIEFS_DIR="$REPO_ROOT/docs/briefs"
mkdir -p "$BRIEFS_DIR"

mode="build"
single_file=""
if [[ "${1:-}" == "--check" ]]; then
    mode="check"
elif [[ -n "${1:-}" ]]; then
    single_file="$1"
fi

python3 - "$REPO_ROOT" "$BRIEFS_DIR" "$PAGES_BASE" "$mode" "$single_file" <<'PY'
from __future__ import annotations
import html
import os
import re
import subprocess
import sys

repo_root, briefs_dir, pages_base, mode, single_file = sys.argv[1:6]
errors: list[str] = []

html_files = sorted(
    f for f in os.listdir(briefs_dir)
    if f.endswith(".html") and f != "index.html"
)
if single_file:
    base = os.path.basename(single_file)
    if base not in html_files:
        sys.stderr.write(f"BRIEF ERROR: File not found in docs/briefs/: {base}\n")
        sys.exit(1)
    check_files = [base]
else:
    check_files = html_files

entries: list[tuple[str, str, str]] = []

for fname in html_files:
    abs_path = os.path.join(briefs_dir, fname)
    with open(abs_path, "r", encoding="utf-8") as fh:
        src = fh.read()

    if fname in check_files:
        if 'name="viewport"' not in src:
            errors.append(f"docs/briefs/{fname}: missing <meta name=\"viewport\" ...> for mobile readability.")
        if "prefers-color-scheme" not in src:
            errors.append(f"docs/briefs/{fname}: missing prefers-color-scheme styling for light/dark readability.")
        if re.search(r"<script[^>]+src=|<link[^>]+href=\"https?://", src, flags=re.IGNORECASE):
            errors.append(f"docs/briefs/{fname}: brief must be a self-contained single HTML file (no external CDN scripts/CSS).")
        # Run unslop check on visible text stripped of tags/style/script.
        plain = re.sub(r"<(style|script)[^>]*>.*?</\1>", " ", src, flags=re.IGNORECASE | re.DOTALL)
        plain = html.unescape(re.sub(r"<[^>]+>", " ", plain))
        proc = subprocess.run(
            [os.path.join(repo_root, "scripts", "unslop-check.sh"), "--text"],
            input=plain,
            text=True,
            capture_output=True,
        )
        if proc.returncode != 0:
            errors.append(f"docs/briefs/{fname}: failed unslop check:\n{proc.stderr.strip()}")

    m_title = re.search(r"<title>(.*?)</title>", src, flags=re.IGNORECASE | re.DOTALL)
    title = html.unescape(m_title.group(1).strip()) if m_title else fname
    m_desc = re.search(r'<meta\s+name="description"\s+content="([^"]+)"', src, flags=re.IGNORECASE)
    desc = html.unescape(m_desc.group(1).strip()) if m_desc else "Bio-Coach visual brief"
    entries.append((fname, title, desc))

if errors:
    for err in errors:
        sys.stderr.write(f"BRIEF ERROR: {err}\n")
    sys.exit(1)

cards = []
for fname, title, desc in entries:
    cards.append(
        f'      <a class="card" href="{pages_base}/{fname}">'
        f'<h2>{html.escape(title)}</h2>'
        f'<p>{html.escape(desc)}</p>'
        f'<span class="url">{pages_base}/{fname}</span>'
        f'</a>'
    )

index_html = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="description" content="Mobile-friendly visual specs, prototypes, and briefs for Bio-Coach.">
  <title>Bio-Coach Briefs</title>
  <style>
    :root {{
      --bg: #ffffff;
      --fg: #111827;
      --muted: #4b5563;
      --card: #f9fafb;
      --border: #e5e7eb;
      --accent: #0a84ff;
    }}
    @media (prefers-color-scheme: dark) {{
      :root {{
        --bg: #0b0d10;
        --fg: #f3f4f6;
        --muted: #9ca3af;
        --card: #151921;
        --border: #252b36;
        --accent: #409cff;
      }}
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
      background: var(--bg);
      color: var(--fg);
      line-height: 1.5;
      padding: 24px 16px 48px;
    }}
    main {{ max-width: 760px; margin: 0 auto; }}
    h1 {{ font-size: 1.75rem; margin: 0 0 8px; letter-spacing: -0.02em; }}
    .lead {{ color: var(--muted); margin: 0 0 24px; }}
    .grid {{ display: grid; gap: 14px; }}
    .card {{
      display: block;
      text-decoration: none;
      color: inherit;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 16px 18px;
    }}
    .card:hover {{ border-color: var(--accent); }}
    .card h2 {{ font-size: 1.05rem; margin: 0 0 6px; }}
    .card p {{ margin: 0 0 10px; color: var(--muted); font-size: 0.95rem; }}
    .url {{ font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.8rem; color: var(--accent); word-break: break-all; }}
  </style>
</head>
<body>
  <main>
    <h1>Bio-Coach Briefs</h1>
    <p class="lead">Single-file visual specs, prototypes, and decision pitches designed for phone and desktop reading.</p>
    <div class="grid">
{chr(10).join(cards)}
    </div>
  </main>
</body>
</html>
"""

index_path = os.path.join(briefs_dir, "index.html")
if mode == "check":
    if not os.path.isfile(index_path):
        sys.stderr.write("BRIEF ERROR: Missing docs/briefs/index.html. Run ./scripts/publish-brief.sh.\n")
        sys.exit(1)
    with open(index_path, "r", encoding="utf-8") as fh:
        if fh.read() != index_html:
            sys.stderr.write("BRIEF ERROR: docs/briefs/index.html is out of date. Run ./scripts/publish-brief.sh.\n")
            sys.exit(1)
    print(f"HTML briefs verified ({len(html_files)} brief(s), mobile-ready, unslopped).")
else:
    with open(index_path, "w", encoding="utf-8") as fh:
        fh.write(index_html)
    for fname in check_files:
        print(f"Published brief URL: {pages_base}/{fname}")
PY
