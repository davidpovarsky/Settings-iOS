# Legacy account confirmation — 2026-12-14

## Product fix

A confirmation sheet can remain open while another client migrates or updates the
primary account. The original `confirmLegacyPrimary` read through the compatibility
API, which returns the secret from both raw legacy credentials and v2 envelopes.
A later confirmation could therefore replace a bound API key, change its approved
origin, or turn an OAuth record into an API key while discarding its client, scopes,
refresh token and expiry.

The original SharedAccountStore now checks the current record while holding its
existing preferences lock. Only `legacyCredentialRequiresMigration` enters the
legacy conversion path. A valid v2 record returns `migrationConflict`, a missing
item returns `accountNotFound`, and malformed-envelope/storage errors propagate.
Rejected confirmations leave secure bytes and account metadata unchanged.
The existing explicit account-save workflow remains the route for changing a
bound account. PublicSettings already authorizes the confirmation call at its
original UI callsite.

## Exact native validation

- Base: `b5ab87df90847a91b11bfeeb0a98e28de55844d8`,
  product branch `feature/itorah-account-center-20261210`.
- Isolated development branch: `fix/settings-legacy-confirmation-0357ceb2`.
- Real runner: `scaleway-mac-2`, arm64 macOS 27.0, Xcode 27.0 (27A266a),
  Swift 6.4, macOS SDK 27.0; one owner and `--jobs 1`.
- Original package staged without dependencies or copied implementations. All 26
  staged file hashes matched the corresponding GCP source manifest.
- Before the guard, five new tests ran: three failing test cases, two passing
  controls, 14 failing assertions. The original failure log is retained.
- After the guard: **36 tests passed, zero failures**: five new legacy-confirmation
  cases, 21 original account-security cases and 10 original migration-recovery cases.
- Baseline UTC: 16:52:46–16:53:06. Fixed UTC: 16:53:59–16:54:03.
- Fixed source-map digest:
  `0c036033775d6cf5ae5d25f8f1b342a5fda7e196cc0d83f02b2b0075fe72509f`.
- Baseline raw log SHA256:
  `84e5e7f05c3eeb74469834f15af92a05868f6609ceb7e0ca8cc93df6c6addcfc`.
- Fixed raw log SHA256:
  `32204b959620c73a47759412cb653239ba7dbc935b070896f84936756053e846`.
- Native XCTest executable SHA256:
  `a9a725200d5f774cb672374c46b45e3194923c8f855d3d63bb843cfb4ea0e436`.

`baseline-manifest.json` and `fixed-manifest.json` record exact source hashes;
`*-result.json` record command, UTC times, exit code and log digest.
`validation-environment.json` records toolchain, binary and retained Mac workspace.
The native tests execute the original SDK using synthetic in-memory credentials
and isolated UserDefaults. No real account, provider request or charge was used.

## Scope

This verifies the SDK's stale-confirmation behavior and its affected original
migration/security tests. It is not signed cross-app Keychain, locked-device,
physical iPad, UI or release acceptance. The existing preferences lock continues
to coordinate account-store/migration writers; this patch does not introduce a
compare-and-swap contract for arbitrary concurrent low-level credential writes.
No entitlement, app identity, dependency, production service or release gate changed.
