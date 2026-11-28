---
name: publish-brief
description: Publish a single-file, mobile-friendly visual HTML brief (spec pitch, UI prototype, council comparison, or UAT summary) to GitHub Pages instead of handing the owner a wall of Markdown.
---

# Publish brief (visual mobile-friendly HTML page for the Product Owner)

Never dump a wall of Markdown when asking the owner to review a spec, approve an outcome trade-off, inspect a prototype, or read a UAT summary. Publish a clean, single-file HTML pitch page readable on iPhone and desktop.

## Design rules

1. **Single self-contained HTML file** under `docs/briefs/<kebab-slug>.html` (inline CSS/SVG/JS only; zero external CDNs).
2. **Mobile-first Apple-inspired typography:** `<meta name="viewport" content="width=device-width, initial-scale=1">`, native `-apple-system, "SF Pro Text"`, automatic light/dark `prefers-color-scheme`, max-width 760px, clean cards, comparison tables, visual diagrams, or interactive UI mockups.
3. **Zero buzzwords and zero slop:** Apply `unslop`. Short scannable sections, concrete numbers, clear decision buttons/options, no filler.
4. **Validate and link:**
   ```bash
   ./scripts/publish-brief.sh docs/briefs/<kebab-slug>.html
   ```
   When running inside T3 Code, also preview and render inline via `html_preview` + `html_render`, and always hand the owner the copiable GitHub Pages link:
   `https://vladyslawwww.github.io/bio-coach/briefs/<kebab-slug>.html`
