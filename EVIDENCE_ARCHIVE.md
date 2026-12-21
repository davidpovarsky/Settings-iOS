# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `restore/itorah-settings-2001-20261203` |
| Parent commit | `784962fdf88eb826d854872fa72998a72f0dda66` |
| Files offloaded | 1 (642 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Settings-iOS/restore__itorah-settings-2001-20261203/evidence.tar.zst` |
| Archive SHA256 | `2f01e57f23e0e2de8b1112a28925cb12d91ff3e9ab348b3a1a6ffdd60be5e37a` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Settings-iOS/restore__itorah-settings-2001-20261203/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 784962fdf88eb826d854872fa72998a72f0dda66 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Settings-iOS/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
