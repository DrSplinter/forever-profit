---
name: issue-implementation
description: Implement a scoped issue against its agreed contract on a dedicated branch.
---

# issue-implementation

Follow AGENTS.md and docs/development.md; these rules remain authoritative.

Confirm base SHA, dependencies and acceptance criteria. Implement the smallest complete change with pure functional core and explicit IO adapters. Reuse existing abstractions; avoid speculative infrastructure. Add regression tests and update documentation. Run relevant checks and hand off commit SHA, changed files, contract deviations and exact test output. Do not merge or claim independent review.
