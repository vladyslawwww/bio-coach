# ADR-0013: Retire Mac Bridge

- Status: Accepted
- Date: 2026-12-28
- Decided by: Project owner
- Issue: #120

The iOS Coach already uses user-provided API keys. The macOS companion still shipped a parallel network service for CLI subscriptions.

Remove the Mac Bridge app, transport, build target, and release archive. Keep the existing API-key providers, Keychain storage, and local tracking and analytics. Package checks enforce the remaining module boundaries. Existing installed bridge binaries and stored credentials require no migration for the iOS app.
