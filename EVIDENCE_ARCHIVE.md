# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `feature/itorah-account-center-20261210` |
| Last commit that still contained the offloaded files | `4b64a45e6a534b2a02ed3bd69f7b8c7a3ac98307` |
| Files offloaded | 11 (45,953 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/Settings-iOS/feature__itorah-account-center-20261210/evidence.tar.zst` |
| Archive SHA256 | `77b3812ac62003afaca0bc603848e03a05bd18247340994818380e494a28e112` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/Settings-iOS/feature__itorah-account-center-20261210/MANIFEST.tsv` |

Restore a file: `git checkout 4b64a45e6a534b2a02ed3bd69f7b8c7a3ac98307 -- <path>` (history is unchanged), or extract the archive.

Files that are referenced by code, scripts, CI workflows, Xcode/SPM manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project were kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/<repo>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` enforce this.

`CODE_ATLAS.md` maps describe their recorded reference versions; offloaded evidence paths listed there
are available at the commit above.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
