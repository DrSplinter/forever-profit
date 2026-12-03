---
name: adversarial-review
description: Critically review a pull request for correctness, simplicity, regressions and missing evidence.
---

# adversarial-review

Follow AGENTS.md and docs/development.md; these rules remain authoritative.

Inspect the actual diff and base contract; seek counterexamples rather than endorsing the author. Check public behavior, invariants, functional boundaries, data provenance, compatibility, tests and unnecessary complexity. For each finding give severity, file/location, triggering case, impact and requested correction. Distinguish blocking defects from suggestions. Recheck fixes on the current head; report self-review honestly if no independent agent exists. Never fabricate approval.
