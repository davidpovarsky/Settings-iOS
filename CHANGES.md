# Changes

## 2026-12-27 — Push registration for iTorah Account

Build 2125 lacked the App Attest entitlement. Registration stopped after the
challenge, and the coordinator lost the failure on restart. The cause still
needs confirmation on a device.

- Enable production App Attest only for `com.itorah.settings`. Preserve the QA
  peer's previous entitlements separately. Check both source and signed output.
- Publish and persist a timestamped failure with a closed stage and code, plus
  a DeviceCheck number or HTTP status when available. Clear it on success.
  Keep raw errors, server content, account identifiers and credentials out.
- Retry temporary failures on foreground after 60 seconds. Keep permanent
  failures manual. AccountKit hides link errors, so retry an unconfirmed link
  once with the cached key.
- Preserve permission timing, Bark's pairing fallback, package pins, existing
  diagnostics statuses and the UI.

## 2026-12-27 — Launch renewal and account changes

Saved errors could block APNs renewal after a server or app fix. Every authorized
launch without pending pairing now requests a fresh token. Retry limits apply
only to foreground returns within the same run.

Account-link failures and their retry limit now clear on relaunch, sign-out,
account switch or a linked profile. Account identity stays in memory. Superseded
token and link callbacks must never replace a newer result or end its progress.
