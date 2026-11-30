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

The shell obtains a snapshot, calls a pure planner and renders its result. Revalidate against fresh state before each user-approved action; prices and availability may change. The recommendation command resumes a bounded search from the frame's OnUpdate handler. Standalone tests load the exact TOC without relying on require.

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
  repeatability. The snapshot retains the reported cooldown, daily flag and
  charge count separately from the one-craft assumption and the snapshot cap.
- Sell prices come from client item data for carried items and items referenced
  by observed recipes or offers. Sales assume access to a suitable merchant.
  Merchant close immediately removes its buy actions from subsequent
  snapshots. A snapshot cannot guarantee a complete buy–craft–sell plan
  across windows with those independent availability and freshness limits.

## Planner

`Planner.reference(economy, prices, constraints)` enumerates small economies.
`Planner.start(economy, prices, constraints, limits)` returns an immutable
continuation, or nil and an invalid result when inventory is missing.
`Planner.advance(continuation, work)` returns a new continuation or nil and
the completed result. Inputs use the snapshot's catalog, inventory and shared
capacities. Constraints may specify an integer millisecond time budget.

Both planners use Plans.evaluate for each transition. For a fixed initial
state, identical remaining action counts imply identical inventory, shared
capacity, elapsed time and plan length for feasible prefixes. The bounded
planner explores each such state once. The bounded planner scans sibling
transitions before descending, so deeper branches cannot consume the budget
before their siblings are tried. It explores profitable children first,
then unpriced children, then children with zero or negative profit. Ordering
within each group is deterministic. Both planners break ties in positive
profit by greater cash change, then shorter plan length. Scoring guards each term and
the final sum against overflow in Lua 5.1's exact integer range.

The chat view attempts up to 48 transitions per frame, 4,096 in total, and
searches up to 12 actions deep. These search limits do not affect the action
limits recorded in the snapshot. “Optimal” applies to fully priced net
changes in that snapshot. Price coverage checks items in the initial
inventory and the nonzero-limit catalog, including unreachable actions.

## Item market queries

This is the M5 local-provider increment. AHledger verification is tracked in
#14. Seven-day history and turnover are deferred to #17 and #18 and have no
fields in this contract. Listing observations supply no demand evidence.

Coverage describes how many reported rows were observed. Consistency
describes whether those rows came from a coherent snapshot. M4 reports
unknown consistency even with complete coverage and rejects invalidated
scans. Prices and tiers are indicative; callers need separate live
verification before treating any tier as an executable purchase.

`ItemMarket.current(observation, market, item, now, maxAge)` takes an optional
observation for an exact market and item identity. The clock and maximum age
are explicit whole seconds. The result carries `status` (missing, stale or
current), source, observed timestamp, age and coverage when available. Stale
quotes retain provenance and omit prices, supply and tiers. Current quotes
may contain an indicative integer copper price and an observed quantity.
Missing fields represent unavailable measurements. Zero is an explicit
measurement.

Commodity tiers contain a unit price and a quantity. Atomic tiers contain the
total lot price, lot size and number of observed lots at that price. The
indicative price is separate from the cost to acquire any particular amount.
Treat the observation and result as immutable. Seven-day history and turnover
are unavailable in this provider.

`ItemMarket.localAuction(history, scope, variant, now, maxAge)`
adapts the validated M4 history reader and tier builder. Pass an explicit
venue scope and full item variant. It preserves the most recent observation
selected by M4 and propagates unavailable or invalidated scan reasons. Supply
counts observed buyout units only. Empty or bid-only observations leave
quantity unknown because M4 cannot certify scan consistency. A whole-lot
indicative unit price rounds down to whole copper and retains the lot's full
price in its tier. The adapter uses no game globals.
