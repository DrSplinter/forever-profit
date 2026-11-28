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

## Core modules

The core lives in `addon/ForeverProfit/Core`. The TOC loads `Resources` before
`Plans` and both publish their functions in the addon namespace. Standalone
tests load that same TOC and source in a fresh Lua 5.1 environment.

- `Resources.money` and `Resources.item(id)` supply the string keys for
  copper and positive integer item IDs. Pass plain maps to `Resources.vector`
  to validate quantities and remove explicit zeros. `add`, `leq`, and
  `subtract` take validated vectors. Quantities and counts are limited to
  2^53 − 1. Addition reports overflow and subtraction reports insufficient
  inventory.
- `Plans.action({ id, input, output, limit, duration, sharedCapacity })`
  validates a definition and copies its vectors. Use nonempty string IDs.
  Pass a catalog keyed by action ID and containing these validated actions to
  `Plans.state(catalog, inventory, sharedRemaining)`. State initializes the
  per-action limits and elapsed time. Supply an explicit count, including
  zero, for each referenced shared capacity. Snapshot provenance travels with
  the economy that supplies the catalog and is not needed to execute it.
- Plans are dense arrays of action IDs. `identity()`, `["then"](first, second)`,
  and `["repeat"](plan, times)` return new arrays. `evaluate(catalog, state,
  plan, timeBudget)` returns the final state or `nil, reason, step`, where
  `step` is the one-based index of the first failing action. If the initial
  state already exceeds the budget, evaluation returns `nil, "time_limit"`
  without an action index. `duration`, `state.elapsed`, and the optional
  `timeBudget` use integer milliseconds in the range 0 to 2^53 − 1. The budget
  applies to accumulated time across evaluations. Resume with the returned
  state and the same catalog. Constructors and plan operations raise an error
  on malformed arguments.

Treat all core values as immutable, including values shared between the input
and result of an empty evaluation.

## Economy snapshots

`Wow/Capture.lua` reads the APIs supplied by `Wow/Session.lua`. The session
supplies timestamps (whole seconds on the client clock), tracks open windows,
and refreshes inventory and sell prices at snapshot time.
`Market/Snapshot.lua` builds an economy from observation maps, an explicit
current time, a maximum age and a finite execution bound. The resulting
`catalog`, `inventory` and `sharedRemaining` use the existing Plans contract.
The caller can use `prices` as the item portion of a vendor liquidation
valuation. Each observation retains its source, timestamp, data and status.
Missing inventory yields no inventory vector. A known price of zero stays in
the price map and yields no sale action.

- The inventory observation uses the key `player` and each sell observation
  uses its item resource key. Multiple current records claiming the same
  inventory or item are all marked `conflicting_observations` and yield no
  inventory, price or action for that key. A sole current record under an
  alias is unknown. Stale records retain their provenance.
- Inventory covers carried bags, the supported reagent bag and player copper.
- Offers consume the copper price for one whole lot. Unlimited lots and
  individual sales use a bound of 100
  executions. Merchant trades are modeled with zero action duration. Finite
  stock for a single-item lot gives its exact execution limit. For finite
  multi-item lots with positive stock, the reported stock is retained and
  capacity remains unknown until its unit is confirmed. Offers of the same
  item in multiple rows are excluded when their stock relationship is unknown.
- Recipes come from the client's current profession filter and expire 60
  seconds after capture. Supported recipes have a fixed item output,
  complete arrays of fixed basic item reagents and no reported extra
  requirements. The duration uses the spell cast time rounded up to integer
  milliseconds. A positive reported charge count bounds craft executions,
  subject to the snapshot cap. One execution is a conservative snapshot
  policy when a supported recipe has no positive reported count and no
  active cooldown restriction. It gives no evidence of the recipe's actual
  repeatability. M3 needs to distinguish verified repeatability, unknown
  cooldown or charge data, and the chosen planning bounds.
- Sell prices come from client item data for carried items and items referenced
  by observed recipes or offers. Sales assume access to a suitable merchant.
  Merchant close immediately removes its buy actions from subsequent
  snapshots. A snapshot cannot guarantee a complete buy–craft–sell plan
  across windows with those independent availability and freshness limits.
