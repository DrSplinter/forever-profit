# Architecture

Functional core, imperative shell.

- src/core: resources, elementary actions, state and plan semantics; no WoW imports.
- src/optimizer: pure bounded search, validation, objectives and diagnostics.
- src/market: pure normalization and later estimation from timestamped observations.
- src/wow: client adapter for recipes, inventory, merchant, auction and events. Convert observations to explicit domain values; retain source, timestamp, missing/stale state.
- src/persistence: versioned SavedVariables and migration; separate stored observations from derived results.
- src/ui: display recommendations, assumptions, confidence, shopping list and craft sequence; no optimization logic.
- tests: standalone Lua unit, generated law, oracle comparison and adapter fixtures.
- scripts: local deployment with explicit target directory and no destructive defaults.

The shell obtains a snapshot, calls a pure planner and renders its result. Revalidate against fresh state before each user-approved action; prices and availability may change. Avoid blocking the game UI: later bounded search can yield through a shell-controlled scheduler with explicit continuation state. No claim of tested game integration until a live smoke test. Choose module loading and test runtime after checking client Lua compatibility; standalone require may not exist in WoW.
