# Roadmap

## Product goal

Help a player discover actionable goldmaking opportunities directly in WoW Forever without regularly visiting or scanning the auction house. Show what to do, required capital, time horizon, target net profit X with estimated probability P of earning at least X, expected profit and the evidence behind each recommendation. The player selects individual opportunities manually and performs transactions; no protected automation. Include opportunities blocked by missing recipes, professions, skill, specialization or reputation as first-class discoverable results, not just currently executable plans. No combined-strategy or portfolio optimization is in scope.

The target architecture is an external Rust companion (data acquisition, history, economic algebra, strategy generation, evaluation and ranking) and a thin Lua addon (character export, validated recommendation import and presentation). This is a proposed evolution of the existing Lua implementation, not a claim that the migration or provider integrations already work. Preserve existing deterministic contracts, regression fixtures and usable client adapters. Explicitly revise docs/semantics.md, docs/architecture.md, README and AGENTS.md as part of implementation before changing their contracts.

## User workflow (release requirement)

1. Start the companion before launching WoW. It automatically synchronizes external market history and catalog data, refreshes recommendations, and publishes a validated cache. Show last successful sync, progress, errors and a manual refresh control; use the last valid cache if offline, clearly marked stale.
2. Launch WoW and click a minimap/addon icon to open the opportunity table anywhere; slash command is a fallback. No profession window, auction visit or scan required.
3. While WoW is running, starting the companion or refreshing data requires `/reload` to import the newly published file. The companion indicates when the new generation is ready; the addon shows its loaded generation and timestamp. Character SavedVariables may only become available on logout/reload; if the export changes at reload, a subsequent sync and reload may be required. Do not promise live file reads or automatic reloads.
4. Browse, sort, filter and expand opportunities; select a trade or inspect how to unlock it. The player chooses independently. No portfolio, combined-plan optimization or automated transactions.

## Foundations (retain)

- M0–M4: client/API verification, Lua test/deploy scaffold, resource/action/plan algebra and laws, character/merchant capture, deterministic vendor planner and atomic auction lots/history. Retain the tested behavior as a reference and optional local observations as supplemental evidence, not a prerequisite for recommendations.
- Reuse the market quote contract, recipe economics and UI work from #22–#24 where compatible. Do not extend duplicated Lua optimization logic merely to complete the previous recipe-only roadmap.

## Next milestones (priority order)

### M5 — External market and vendor data + companion proof of concept

- Verify candidate public sources (auctionhouse.tk.gg, AHledger, ForeverDB and alternatives) against actual Forever market/realm/faction, item variants, timestamps, schemas, history coverage, rate limits and permission to cache/redistribute. No provider or endpoint is assumed verified by this roadmap. Select a primary provider and define a replaceable adapter; if no lawful usable provider exists, report the blocker rather than silently requiring scans.
- Rust companion fetches and caches current auction lots and historical price/quantity observations independently of the game; retain at least 14 days where allowed, expose seven-day views, gaps, coverage, provenance and freshness. Preserve indivisible lots and distinguish indicative prices from executable offers. Disappearance is not confirmed sale.
- Obtain external vendor buy/sell prices, stock/lot sizes, location, faction, requirements, recipes and disenchant tables where available. Build a versioned Forever-specific catalog independent of learned recipes: profession/skill/specialization, recipe and learn-item IDs, vendor/trainer/quest/reputation/drop sources, costs, requirements, zone/map IDs and coordinates, NPC/mob/boss and dungeon names, and sourced drop rates when available. Start with Leatherworking including Tribal, then extend to other professions; retain unknown sources explicitly. Derive character-specific buy prices from verified Forever reputation/discount rules and rounding; distinguish base and already-discounted quotes, unknown reputation, finite stock and accessibility. Never assume a generic retail discount schedule or use unknown prices as zero.
- Define normalized versioned data contracts, explicit clock and deterministic fixtures. Export character gold, inventory, known recipes/professions, reputations and own auctions/outcomes where verified client APIs permit. Preserve missing vs zero, timestamps and identity.
- Prove file handoff: read persisted character SavedVariables after supported logout/reload, write an atomic generated data-only Lua file in the addon directory, load via TOC/reload. Validate schema/version, character/market identity, stale data and safe escaping; do not overwrite live SavedVariables or execute arbitrary downloaded Lua. Verify client compatibility and document update latency. No HTTP in addon, no injection.
- Acceptance: externally sourced market and vendor snapshot plus character export round-trip into a minimal in-game display without a local AH scan, or explicit provider/client blocker. Test malformed/stale/partial data and reputation price fixtures.

### M6 — Shared economic algebra and opportunity pipeline

- Retain deterministic partial state transformations as a special case. Specify state including cash, inventory, market, time, capacities, pending listings/bids/mail and character constraints. Plans denote probability kernels over explicit success/failure states conditional on an explicit economic model. Distinguish instant buy_vendor, sell_vendor, buyout, bid, list, cancel, craft, disenchant, wait and supported transfer/collection operations. Listing locks items and deposit; proceeds only become available on modeled settlement. Wait advances market and pending events. Preserve atomic lots, finite capacities, exact integer copper and feasibility of every prefix.
- Define identity, sequential composition, repeat and observable-result-dependent bind/branching; test identity/associativity and deterministic equivalence. Do not assume independent outcomes or allow decisions to see latent future information. Only assert wait composition under the appropriate time-evolution model.
- Strategy generates individual candidate Plans from observed state, catalog and explicit configuration, including hypothetical plans with unmet prerequisites represented separately; Evaluator maps a Plan and model to a distribution of terminal profit and cash change; Opportunity combines plan, strategy provenance and evaluation. Rank/filter separately; no strategy-specific duplicated profit logic.
- First generators: vendor arbitrage, vendor resale, crafting and vendor shuffle. Add material flipping, sniping, stack/bid flipping, temporal arbitrage, disenchant shuffle, market reset, speculation and cross-market arbitrage incrementally as data and client mechanics permit. Express them through common plan operations, not separate economic semantics.
- Separate economic profit (including owned-material opportunity cost and residual inventory under explicit valuation) from realized cash, capital committed, refundable deposits and elapsed time. Missing valuation remains unknown. Preserve Moonglow Vest overproduction regression, compare direct material sale, cap quantities using evidence, account for unsold stock.
- Acceptance: Rust pure core, fixtures cross-checked against existing deterministic Lua semantics, explicit contract changes, reproducible evaluation and bounded generators; no synthesis of combined strategies, portfolio optimization or requirement to find a globally optimal plan.

### M7 — First external-data-driven in-game Opportunities release

- Versioned recommendation export from companion; addon renders multiple strategy results without duplicating economic logic. Reuse compatible UI and adapter work in #22–#24. Open via a minimap/addon icon anywhere in game, with /foreverprofit opportunities as fallback; no profession window required.
- Rows show strategy/item, required capital, target net profit X, estimated P(profit >= X by horizon), expected profit, horizon, evidence quality and source age. When probability cannot be estimated defensibly, show unknown and conditional margin separately; do not present conditional profit as expected profit or guaranteed sale.
- Default rank by achievable profit at a configurable confidence threshold and horizon, with budget/risk filters; allow expected profit/day and ROI sorting. Unknown-confidence results remain separate from probability-ranked results. Drill-down: executable steps, specific lots/quantities, vendor location/reputation price, recipe/materials, fees, deposits, cash versus economic profit, break-even, distribution and assumptions.
- Revalidate fresh availability before execution; conflicting plans may consume the same gold or lot. Do not treat the table as an executable portfolio. User performs all transactions.
- Acceptance: live Forever UI with imported opportunities for multiple strategies and no manual AH scan; report live blockers honestly. Test import, filtering, sorting, details, missing values and conflicting opportunities.

- Include locked and unlocked opportunities in the first release. Show status (ready, missing recipe, insufficient skill, missing profession/specialization/reputation, unknown) and filters for each. Never silently omit a profitable catalog recipe just because it is not learned. Distinguish hypothetical operating profit from acquisition/unlock costs and currently executable profit; do not assume prerequisites are free or immediately obtainable.
- Expanded locked rows show required/current skill, recipe name, how to acquire it, trainer/vendor name, faction and reputation requirement, purchase cost and availability; for drops show source mob/boss, zone/dungeon and verified drop rate if known; for quests show quest and requirements; for auction-tradeable patterns show current quote. Show missing information honestly. Provide clickable vendor map location/pin via verified OpenMap integration, with zone and coordinates and a supported built-in map fallback if integration unavailable. Verify actual installed OpenMap API and map coordinate conventions before implementation; do not invent waypoints or drop rates.
- Acceptance additionally covers unknown recipe status, insufficient skill, locked opportunities without a profession open, map pin/fallback, icon launch, initial automatic sync and manual refresh followed by reload.

### M8 — Market history, probabilistic evaluation and calibration

- Model sale probability, time-to-sale, price/quantity dynamics, expiry, cancellation and correlated market outcomes. Track confirmed own sales separately from inferred turnover; no fabricated sales from listing disappearance. Calibrate/backtest using time-ordered data without lookahead, report sample sizes, uncertainty and out-of-sample performance. Do not display numerical confidence unsupported by evidence.
- Compute profit distributions and quantile-style target X = greatest x with P(profit >= x by horizon) >= configured P. Report downside probability and cash exposure separately. Deterministic vendor opportunities may have certainty only conditional on valid executable quotes and model assumptions.
- Extend history UI with aligned seven-day material/product/cost/margin/supply charts; preserve gaps. Add additional strategy generators as evidence becomes available.

### M9 — Expanded catalog and execution details

- Expand first-release recipe discovery across professions and source types. Improve acquisition costs and payback (successful sales count, not guaranteed time), skill progression requirements, map coverage and provenance.
- Consolidated shopping list, executable lots, missing materials, craft order, vendor locations, suggested listing prices and quantities. Track outcomes and unsold stock to prevent overproduction.

## Out of scope

Combined-strategy synthesis, portfolio selection, global optimization, and further optimizer development. Keep the existing deterministic planner as a reference only. Sequential operations inside one individual strategy (e.g. buy, craft, list, wait) remain supported.

## Development rules

Functional core, imperative shell. Explicit model/clock/randomness, pure domain operations, no UI business logic. Keep Lua runtime compatible with verified client APIs; Rust is external only. Test algebraic laws, failures, fixtures, provider contracts and migrations. Maintain provenance and report missing/stale data, model uncertainty and actual test status. Provider access and client compatibility are release gates, not assumptions. Focused issues and PRs; no automatic merges. This roadmap supersedes the recipe-only direction in #6/#12 (tracker #25).
