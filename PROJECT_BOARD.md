# Project Board

This is a living working-memory document for this repository.
It is intentionally lightweight. Humans and coding agents should update it when useful discoveries, ideas, plans, optimizations, problems, or follow-up work arise during normal development.
Do not turn this into a duplicate issue tracker or a dump of temporary thoughts.

## Inbox

- Account support exports use the shared DiagnosticsKit host adapter with no transport. Keep the adapter stable during preview and verify the JSON appears before tapping Share. APNs authorization alone does not mean registration or pairing succeeded. Validate both SDK revisions when updating dependencies.

Quick captures that still need classification.

## Ideas & Opportunities

Potential improvements, features, optimizations, or architectural ideas.

## Discoveries & Tips

- 2026-11-30: Current native Maktabah uses `Source/ChavrusaText-iOS.entitlements`,
  which already includes `group.com.itorah.shared`. `Source/Maktabah.entitlements`
  belongs to the separate macOS product. ChavrusaText/Maktabah are aliases of the
  same verified iOS bundle; do not count them as two installed consumers.
- Current Hanlin stores immutable Keychain generations with read-back and recovery.
  Anytype/Pinkha has its own account/source authority. Shared-account adoption must
  preserve these contracts through explicit selection, not replace their stores.

Useful technical discoveries, undocumented behavior, shortcuts, implementation tricks, platform behavior, or reusable knowledge discovered while working.

## Experiments / Investigations

Things worth testing or researching before deciding whether to implement them.

## Open Questions

- [ ] Shared models: decide whether manually typed models need a marker, so that a
  refresh in another app does not remove them. Today the refreshing app must include them.
- [ ] Record physical-device authentication/lock/restart and signed cross-app
  acceptance separately from simulator behavior. See Asana project 1221005219811737.
- [ ] Confirm current downstream Pinkha distribution identity before adding it to
  the registry; the Anytype development identity differs from legacy ChavrusaNotes.
- [ ] Confirm distribution rights for inherited upstream source; the audited
  baseline has no root LICENSE. Public resources now avoid extracted system assets.

Important unresolved questions or uncertainties.

## Planned / Todo

Concrete work that is worth doing but is not part of the current task.

Use Markdown checkboxes where useful:

- [ ] Example item

## Done

- [x] 2026-12-25: After signing in succeeds, a cloud closes around the person of the icon and
  "Signed in" appears, for 0.9 s. Not at launch: people come here for one setting. Owner
  request.
  - Where: `AppOpening.swift` (the same file in every iTorah app),
  `AppOpeningArt+Settings.swift`, one line in the sign-in sheet of `ITorahAccountCenter`.
- [x] 2026-12-14: Reject stale legacy confirmations after another client has bound
  the primary credential. Preserve its origin, OAuth context and metadata.
  Five new regression cases plus 31 original native SDK checks passed; original
  failures and exact source/toolchain receipts are in `evidence/amir-v5-0357ceb2/`.
- [x] Separate the public iTorah Settings product from private-API research sources.
  - Implemented: 2026-11-30. Public target, source/binary gate and Lab isolation.
  - Native archive verification is tracked in release evidence, not inferred here.
- [x] Replace silent credential failures and false synchronization badges with
  explicit status, bound account records, durable metadata and verified migration.

Completed items that are still useful to retain because they document an important decision, discovery, or implementation.

Example:

- [x] Example improvement
  - Implemented: YYYY-MM-DD
  - Commit/PR: ...
  - Notes: ...

## Archive

Older completed/superseded items that still have historical value.
