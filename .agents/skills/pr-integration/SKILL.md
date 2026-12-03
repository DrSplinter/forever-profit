---
name: pr-integration
description: Integrate verified pull requests and persist roadmap progress.
---

# pr-integration

Follow AGENTS.md and docs/development.md; these rules remain authoritative.

Inspect current head SHA, base, required checks, review threads and permissions. Ensure all applicable quality gates are evidenced and no blocking findings remain. Update PR summary with actual checks and limitations. Merge only with explicit authorization and satisfied repository protections; pin expected head SHA. Verify merge on main before closing completed issues. Update progress with commit, scope, blockers and next action; if blocked, preserve PR and return to coordinator.
