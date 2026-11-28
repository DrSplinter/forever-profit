# ForeverProfit

A World of Warcraft Forever addon that recommends what to buy, craft and sell to maximize profit under resource, capital and market constraints.

## Design

The economic model and planner are pure Lua, independent of the game client. WoW adapters gather observations; the UI presents recommendations. The player approves and performs transactions through supported game interfaces.

- [Agent instructions](AGENTS.md)
- [Economic semantics](docs/semantics.md)
- [Architecture](docs/architecture.md)
- [Roadmap](docs/roadmap.md)

First vertical slice: recommend profitable vendor crafting using observed purchase offers, known recipes, available inventory and vendor sell prices. Auction sales and demand prediction follow.

Client API compatibility is unverified. No claim of optimality is permitted without an exact solver or a certified bound.
