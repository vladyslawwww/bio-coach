# Apps/BioCoachMacBridge surface rules

- Optional macOS menu bar companion exposing local user-owned CLI agent subscriptions (`claude`, `codex`) to iPhone over LAN/Tailscale.
- Bind ONLY to loopback or explicitly paired authenticated LAN/Tailscale sessions; never expose unauthenticated endpoints on `0.0.0.0`.
- Never log raw health payloads or secrets to stdout; use `OSLog` with `.private` privacy annotations.
