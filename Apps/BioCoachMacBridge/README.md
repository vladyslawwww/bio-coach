# Set up Mac Bridge

Mac Bridge uses Claude Code signed in to your subscription on your Mac. Use a Claude Code release that supports `--safe-mode` and structured output. Install it as `~/.local/bin/claude`, `/opt/homebrew/bin/claude`, or `/usr/local/bin/claude`. Sign in to Claude Code before starting the bridge. See the [Claude Code CLI reference](https://code.claude.com/docs/en/cli-reference).

1. Open Bio-Coach Bridge on the Mac. In its menu bar window, click **Start Bridge** and verify it is listening on `127.0.0.1:8765`.
2. Make the service reachable from your iPhone with a private HTTPS proxy to `http://127.0.0.1:8765`. With Tailscale on both devices, run `tailscale serve --bg http://127.0.0.1:8765` on the Mac and use the HTTPS URL it displays. See [Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve).
3. On the Mac, turn on **Show Pairing Token**. In iPhone **Daily Coach > Mac Bridge Settings**, enter the HTTPS origin and pairing token, then tap **Pair Mac**.
4. Tap **Send Score Bands to Mac** when you want a suggestion. Each request sends five score bands, and the local action stays available if the Mac or subscription is unavailable.

Use **Update Pairing** to replace the address or token. **Unpair Mac** removes both values from the iPhone's Keychain. On the Mac, **Replace Pairing Token** revokes the previous token and stops the listener. Start the bridge again and re-pair using the new token.
