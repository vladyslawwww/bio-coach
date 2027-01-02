#!/usr/bin/env bash
# Draws docs/media/social-preview.png from social.html. Needs Google Chrome, or its path in CHROME.
cd "$(git rev-parse --show-toplevel)" || exit 1
"${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" --headless --hide-scrollbars \
    --allow-file-access-from-files --window-size=1280,640 --virtual-time-budget=3000 \
    --screenshot="$PWD/docs/media/social-preview.png" "file://$PWD/scripts/demo-film/social.html" 2>/dev/null
ls -l docs/media/social-preview.png
