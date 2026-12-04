# External market proof of concept

This standalone Rust crate is the first M5 experiment. It reads a public
AHledger price response and turns it into a small, versioned domain value. It
does not scan the auction house, write an addon file, create recommendations,
or treat estimated sales as confirmed player sales.

## Run

```powershell
cargo run --manifest-path companion/Cargo.toml -- forever.pvp.horde.us 2589
cargo test --manifest-path companion/Cargo.toml
```

The command performs one read-only HTTPS request to:

```text
https://api.ahledger.com/v1/prices/{market}/{itemId}?range=7d
```

It prints a debug representation of the normalized snapshot. Use a market ID
returned by `GET /v1/markets` and a Blizzard item ID. The companion receives no
character data and does not send any data to the provider.

## Contract boundaries

- Copper, quantities and auction counts are `u64`; `Option<u64>` represents an
  unavailable measurement and is never converted to zero.
- `latest: null` becomes `current: None`. It is not a zero-price quote.
- Provider timestamps must be RFC 3339 and are retained instead of being
  replaced by a local clock.
- A response market must exactly match the requested market.
- The provider's `sales.estimatedPerDay` remains an opaque decimal string and
  is explicitly an estimate. It is not evidence of a sale by this character.
- The prototype has no cache yet. A production adapter must honour the
  provider's `Cache-Control` response header and persist provenance, gaps and
  freshness separately from derived opportunities.

## Provider findings (2026-12-03)

| Source | Verified documented capability | Limits and decision |
| --- | --- | --- |
| [AHledger API](https://ahledger.com/developers) | Public JSON market list, current price/quantity, 24-hour/7-day hourly history, 30/90-day daily history, and optional turnover estimate. Values are copper; example market IDs are `forever.pvp.horde.us`. | Primary POC candidate. Free for personal/community use with attribution; commercial use requires a licence. Honour `Cache-Control`. The provider describes scans as full scans; this prototype still records no fabricated coverage guarantee. |
| [Forever AH API](https://forever-ah.com/api/) | Public, no-key JSON for current market tables, individual auctions, history, stats, shopping and crafting. About hourly per house; it requests roughly one request per second and credit. | Viable fallback/source comparison. Its `sold per day` is inferred from disappeared auctions, so it is only an estimate. |
| [auctionhouse.fyi](https://auctionhouse.fyi/docs/api) | Public Forever read API with JSON, millisecond timestamps and integer copper prices; player-sourced data, six markets. | Candidate for a replaceable provider adapter. Its public documentation says uploads require authentication, but reads do not. Exact read schema and cache terms still need a live contract fixture. |
| [wowdb](https://wowdb.dev/) | Forever item/spell data, recipes from Blizzard's API, and player-observed vendors, drops, NPCs and quests. | Catalog-research candidate only. Its API schema, update cadence and redistribution terms must be verified before ingestion. Missing player observations are not negative facts. |

The live endpoint could not be contacted from this development sandbox because
DNS resolution for `github.com` and external API hosts is unavailable. The
fixtures encode the provider's documented response example; they are not
presented as a captured production response. Run the command above on a
networked development machine before accepting this adapter.


