---
name: contract-testing
description: Derive independent tests and execute quality gates for a change.
---

# contract-testing

Follow AGENTS.md and docs/development.md; these rules remain authoritative.

Read the specification before implementation details. Trace acceptance criteria to tests. Include failure cases, boundary values, deterministic property tests and differential oracles when relevant. For economics check missing vs zero, overflow, prefix feasibility, deposits, stock and uncertainty. Run README and CI checks plus applicable Rust formatting, clippy and tests. Report commands, actual exit results, gaps and reproducible counterexamples. Do not weaken tests to match implementation.
