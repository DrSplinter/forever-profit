# Development checkpoint

GitHub issues and PRs are authoritative for current status. Reconcile this checkpoint with main and current reviews at the start of every run.

- Roadmap tracker: #25.
- Existing Lua implementation is the deterministic reference; Rust migration and external data are not presumed complete.
- Review PR #38 (economic contract) and check its actual current status before implementing #33/#34.
- Start by inspecting #27 (external market proof of concept), #29–#32 (data and handoff) and #33–#37 (core, strategies and UI). Resolve dependencies from current issues, not just issue numbers.
- External provider access, caching permission, live Forever mechanics and OpenMap API must be verified before claims of release readiness.

## Checkpoint format

Update this section or link to a more recent durable issue/PR checkpoint when work is interrupted.

| Field | Value |
| --- | --- |
| Active issue / PR | Not yet selected by the next run |
| Branch / commit | Resolve from current GitHub state |
| Completed scope | Reconcile with merged PRs |
| Checks and actual results | None recorded by this documentation change |
| Blockers | External and live verification gates remain |
| Next action | Inspect open PRs, CI and dependency-ready issues |
