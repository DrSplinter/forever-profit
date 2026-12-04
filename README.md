# ForeverProfit

A World of Warcraft Forever addon that recommends what to buy, craft and sell to maximize profit under resource, capital and market constraints.

## Design

The economic model and planner are pure Lua, independent of the game client. WoW adapters gather observations; the UI presents recommendations. The player approves and performs transactions through supported game interfaces.

- [Agent instructions](AGENTS.md)
- [Economic semantics](docs/semantics.md)
- [Architecture](docs/architecture.md)
- [Roadmap](docs/roadmap.md)
- [Autonomous development process](docs/development.md)
- [Development checkpoint](docs/progress.md)

For an autonomous coding agent, use the short start prompt in the development process. The roadmap describes the intended Rust companion and thin Lua addon; the current Lua implementation remains the reference until migration is verified.

First vertical slice: recommend profitable vendor crafting using observed purchase offers, known recipes, available inventory and vendor sell prices. Auction sales and demand prediction follow.

The bootstrap loaded in Forever build 71139. Feature APIs still need verification. No claim of optimality is permitted without an exact solver or a certified bound.

## Checks

From the repository root, run the standalone tests with Lua 5.1 on your PATH:

```powershell
lua tests/smoke.lua
lua tests/algebra.lua
lua tests/snapshot.lua
lua tests/planner.lua
lua tests/auctions.lua
lua tests/item_market.lua
lua tests/opportunity.lua
lua tests/opportunities_ui.lua
```

Preview deployment to your client's existing AddOns directory, then run the same
command without `-WhatIf` to install into a new `ForeverProfit` directory.
Deployment refuses to replace a previous installation.

```powershell
.\scripts\deploy.ps1 -AddOnsPath 'C:\Path\To\World of Warcraft\_forever_\Interface\AddOns' -WhatIf
```

Follow the [live smoke checklist](docs/wow-api.md#live-smoke-checklist) to verify
client compatibility.

Use `/foreverprofit snapshot` to inspect the current capture. Open a merchant
to capture purchase lots and open a crafting profession to capture its filtered
list of learned recipes. The command reports known, unknown and stale observations.

Use `/foreverprofit plan` to show an ordered vendor plan in chat with profit,
cash change, price coverage and search status. It uses the current snapshot
and vendor liquidation prices. Run it again after the inventory, merchant
or profession changes.

With the auction house open, use `/foreverprofit auction scan` to request a
read-only scan. Leave the window open until the addon reports completion or
partial results. `/foreverprofit auction history` shows the latest saved scan.
The report includes row coverage, consistency, the observed auctioneer when
available, and counts by rejection reason. The addon keeps four current-format
scans across reloads and accepts at most one local request every 15 minutes.
Prices for indivisible lots are in copper for the whole lot.

Open a profession and run `/foreverprofit opportunities` to browse supported
learned recipes. Refresh when your inventory or observations change. The
window displays its auction venue and uses exact item variants from observations
up to 30 minutes old. You can enter a target price for the selected recipe.
Enter assumed fees in basis points and the refundable deposit per unit in
copper, then choose **Apply assumptions**. The detail view compares the net
auction estimate and observed vendor value of owned materials. It recalculates
for your selected craft quantity and flags hypothetical quantities. Cash
estimates for missing reagents use current merchant offers or an indicative
auction basket that respects whole lots and observed volume. Confirm availability
in the auction house. Own listings and confirmed sales are unavailable, so
suggested production is limited to one trial craft.
