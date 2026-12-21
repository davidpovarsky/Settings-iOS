# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/itorah-settings-public-20261130` |
| Parent commit | `ed5d7f1a5398593431bc0c14634ad6342589ba74` |
| Files offloaded | 1 (642 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Settings-iOS/codex__itorah-settings-public-20261130/evidence.tar.zst` |
| Archive SHA256 | `675582e78f049d5475f4e1db4bded0d19311d935b512069edf7958ea443af494` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Settings-iOS/codex__itorah-settings-public-20261130/MANIFEST.tsv` |

Restore any offloaded file: `git checkout ed5d7f1a5398593431bc0c14634ad6342589ba74 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Settings-iOS/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
