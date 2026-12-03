# Agent instructions

Read README.md, docs/semantics.md, docs/architecture.md, docs/roadmap.md, docs/development.md and docs/progress.md before implementing any issue. For autonomous roadmap requests, follow the full development loop in docs/development.md, including durable checkpoints and quality gates. Treat the specification as the contract; propose changes explicitly in a PR rather than silently changing semantics.

- Use pure functions and explicit inputs/outputs in core and optimizer. Treat tables crossing these boundaries as immutable values; no global mutable state, hidden IO, clocks, random sources or WoW API calls.
- Keep domain vocabulary independent of WoW. Prefer composition over duplicated logic and avoid speculative abstractions.
- Validate external data at adapter boundaries; distinguish missing data from zero. Use integer copper and integral item quantities; guard exact integer range of the target Lua runtime.
- Test public contracts, algebraic laws, counterexamples and failure paths. Use deterministic generated tests and a small exhaustive oracle for solver tests.
- Verify Lua dialect, TOC interface and game APIs against the installed Forever client. Document evidence in docs/wow-api.md; never fabricate API behavior or report unrun tests as passed.
- Do not automate protected transactions or bypass client restrictions. Recommendations are user-approved.
- Keep dependencies minimal and compatible with both standalone testing and the client. The Lua addon must not require network access; the external companion may use verified providers and must support a clearly marked last-valid offline cache.
- Work on one issue per branch. Run documented checks, report results and limitations, open a PR referencing the issue. Do not merge automatically unless the user explicitly authorizes autonomous merging and all repository protections, independent approval requirements and quality gates are satisfied. Never bypass them.

## Agent skills

Use the repository skills under `.agents/skills/` for the corresponding phases of the autonomous workflow. For full-roadmap requests start with `roadmap-coordinator`; load the relevant skill in each delegated agent or execute its procedure explicitly if delegation is unavailable. See docs/development.md for the role mapping.
