# Roadmap

## Product goal

Help a player decide what to buy, craft and sell in a few minutes, without producing unsellable stock. A profitable listing is not evidence of demand. The next usable release is an in-game opportunity browser, not a more advanced optimizer.

## Foundations (retain)

- M0: client compatibility, Lua dialect, test/deploy scaffold.
- M1: resource/action/plan algebra and laws.
- M2: learned recipes, inventory, merchant observations.
- M3: bounded deterministic vendor planner and chat view. Retain the implementation and tests; defer further optimizer work.
- M4: auction scanning, atomic lots, price/quantity observations and versioned history (finish/review PR #11 before relying on its APIs). Do not require a complete local scan for the first UI when a validated external source is available.

## Next milestones (in priority order)

### M5 — Market data contract and first provider

- Define a pure query contract for current item price/quantity, timestamp, market identity, source, coverage, and optional seven-day history and turnover estimates. Keep missing, stale and known-zero distinct.
- Verify AHledger's actual Forever Lua API, available fields, market scope, update cadence and installation requirements in the client before integrating. Make it an optional adapter; retain local auction observations as fallback. No external network service is required at addon runtime.
- If the integration cannot supply a field, report it as unavailable; do not invent data or block UI development. Use deterministic fixtures and a local provider to unblock M6.
- Support price tiers and indivisible lots where observed. Do not equate indicative unit prices with executable purchase quotes.
- Acceptance: standalone provider/normalization tests, and documented live API evidence or explicit pending verification.

### M6 — First usable Opportunities UI (release gate)

Deliver a compact in-game window (e.g. /foreverprofit opportunities) for the player's learned recipes, using pure per-recipe queries rather than the optimizer.

- Sort/filter by net profit per unit, return on economic cost, capital required, availability and demand evidence. Show product, material cost, target listing price, estimated AH fee, deposit exposure, net profit conditional on sale, ROI, current supply and data age/source.
- Distinguish cash required from the opportunity cost of owned materials, and compare selling materials directly against crafting. Verify fee/deposit rules; label assumptions. Unknown prices must not become zero.
- Selecting a row opens material requirements, owned/missing quantities, observed purchase tiers, break-even price and available market evidence.
- Show a suggested **additional** craft quantity, adjustable by the user. Deduct relevant owned finished stock and own active listings when known; show limitations if these are unknown. Default to at most one test unit when demand is unknown or weak, and zero when already stocked, unprofitable or not safely evaluable. Larger suggestions require explicit demand evidence and a conservative configurable cap; never treat whole-market sales as the player's sales.
- Distinguish observed supply, estimated turnover and confirmed own sales. Do not infer demand solely from positive margin, listing count or vanished auctions. No guarantee of sale.
- Acceptance regression: a hypothetical Moonglow Vest with positive quoted margin but no sales evidence must never receive a default recommendation to craft 20 units; existing unsold stock must suppress additional production. Test missing prices, stale data, zero/negative profit, insufficient stock/cash, and known vs unknown demand. Verify UI opens and renders real learned Leatherworking recipes in Forever or explicitly report the live blocker.
- Ship this milestone before building a comprehensive recipe catalog, companion application or portfolio optimizer.

### M7 — Seven-day market history and sell-through

- Persist compact timestamped per-item price and supply observations for at least 14 days separately from bounded raw scans. Preserve market scope, coverage, gaps, and provenance; do not combine incomparable scans.
- Show seven-day charts of product price, component prices, derived historical craft cost and conditional profit, and listed quantity. Align timestamps; no fabricated interpolation across missing data.
- Prefer verified external history when available. Clearly label estimated market turnover, methodology and uncertainty; disappearing listings are not confirmed sales. Track own confirmed sales, expirations and cancellations separately where verified APIs permit; show counts and time window.
- Add conservative demand/stock-based quantity guidance and explain the evidence. Report unknown when no defensible estimate exists.
- Acceptance: fixtures for partial scans, gaps, cancellations, expirations, stock changes, stale history and seven-day aggregation. Live UI shows history or explicit missing-data state.

### M8 — Recipe Discovery and acquisition economics

- Introduce a versioned Forever-specific recipe catalog, initially Leatherworking (including Tribal), extensible to other professions. Record recipe ID, output, reagents, skill, specialization, requirements, learn-item ID and acquisition source. Distinguish known recipes from unknown/unobserved status; validate catalog provenance and version.
- Display profitable unlearned recipes, acquisition method and current pattern AH price/availability or verified vendor cost. Unknown or unobtainable is not free. Include requirements and distinguish hypothetical profitability from currently craftable recipes.
- Compute number of successful sales needed to recover acquisition cost (ceiling of cost divided by positive net profit); never present it as guaranteed time to payback.
- Acceptance: known/unlearned recipes, tradeable patterns, missing pattern prices, blocked specialization and zero/negative profit tested; discovery UI filters and sorts these opportunities.

### M9 — Shopping and selling workflow

- For user-selected quantities, provide a consolidated shopping list, executable lot cost when available, missing materials, craft sequence and suggested listing price/quantity. Revalidate fresh data and inventory.
- Show unsold inventory and own auction outcomes to discourage repeated overproduction. User approves and performs transactions through supported interfaces; no automated protected transactions.

### M10 — Optional external history import

Only if existing providers cannot supply sufficient history: verify public API terms, limits and schemas; implement optional companion/import with versioned validated data, caching and market identity. Addon does not make HTTP calls. Document reload/import requirements and do not overwrite live SavedVariables. No mandatory companion dependency.

## Deferred

Further portfolio optimization, probabilistic policies, multi-stage search, flipping and disenchant optimization. Revisit only when market evidence and the opportunity workflow are useful in practice. Preserve the existing algebra, vendor planner and tests.

## Development rules

Each milestone is a reviewable increment. Follow AGENTS.md: pure economy queries and explicit data inputs, imperative adapters, no optimization/business logic in UI, verified client APIs, deterministic standalone tests and honest live-test status. Propose changes to the economic contract explicitly. Split milestones into focused issues/PRs; do not silently implement the superseded M5–M7 plan. The main success metric is actionable, evidence-aware recommendations that reduce unsold stock, not theoretical profit or solver optimality.
