# Client API evidence

Live smoke test status: the bootstrap and M1 both loaded and responded in-game
before and after `/reload`. AddOns list settings remain unconfirmed.

## Installed client evidence

Observed on 2026-11-28 in the local World of Warcraft installation.

| Source | Observation |
| --- | --- |
| Installation-level `.build.info` | Product `wowf`, version `1.60.1.71139` |
| `_forever_/Wow.exe` file metadata | File version `1.60.1.71139` |
| TOCs for installed ForeverLootSparkles, ForeverDungeonJournal and ForeverBiS | All declare `## Interface: 16001`, used for the bootstrap TOC |
| Installed ForeverDungeonJournal `Core/Journal.lua` | Uses `local ADDON_NAME, FDJ = ...` for loader arguments |

## Live client evidence

On 2026-11-28, a screenshot of the in-game response to `/foreverprofit`
after `/reload` showed the following line (chat wrapping removed):

```text
ForeverProfit loaded | version=1.60.1 | build=71139 | interface=16001 | lua=Lua 5.1 | require=nil
```

The command registered successfully after the bootstrap checked that the TOC
loader supplied the expected addon name and a namespace table. The runtime
reported Lua 5.1 and a nil global `require`. The runtime interface matched
the bootstrap TOC. The tester confirmed the same output before `/reload`.

For M1, the installed executable still reported version `1.60.1.71139`.
The installed ForeverDungeonJournal TOC declared interface `16001` and used
nested Lua entries such as `Core\Bootstrap.lua`. ForeverProfit uses that path
form for its core modules. On 2026-11-28, the tester supplied screenshots of
the following M1 response before and after `/reload` (chat wrapping removed):

```text
ForeverProfit loaded | version=1.60.1 | build=71139 | interface=16001 | lua=Lua 5.1 | require=nil | core=loaded
```

The `core=loaded` suffix confirms both core modules loaded before the command
registered in each session.

## M1 standalone verification

On 2026-11-28, both `tests/smoke.lua` and `tests/algebra.lua` passed on Lua
5.1.5 after the review changes. The algebra suite covered integer
millisecond boundaries, empty plans on resumed states, and composition
under a fixed budget. A temporary deployment verified `-WhatIf`, matching
hashes for the TOC and its Lua entries, and refusal to replace an existing
installation.

## Live smoke checklist

1. With the client closed, deploy to the installed Forever client's
   `Interface/AddOns` directory using the command in the README. Move the
   existing `ForeverProfit` folder outside `AddOns` before deploying an update.
2. Start Forever and verify that ForeverProfit appears in the AddOns list and
   is enabled without enabling out-of-date addons for this check.
3. Enter the world and run `/foreverprofit`. Expect a line beginning with
   `ForeverProfit loaded` and containing version, build, interface, Lua version
   and the type of `require`. For M1 the line must end with `core=loaded`,
   which confirms both core modules loaded before the command registered.
   Record the exact line and any Lua errors.
4. Run `/reload`, then `/foreverprofit` again. Verify the same report and
   record whether the addon loaded both times.
5. Update the evidence and status with observed results, including any
   difference from the TOC or local file metadata.

## M2 snapshot evidence

Blizzard UI source mirrored for Forever reports version `1.60.1.71139` in
[`version.txt`](https://github.com/Gethe/wow-ui-source/blob/forever/version.txt).
Its [merchant UI](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Vanilla/MerchantFrame.lua)
uses `GetMerchantItemInfo` price per stack, `stackCount`, `numAvailable`,
purchase eligibility, and extended or currency costs. The installed RXPGuides
`functions.lua` also maps those fields from `C_MerchantFrame.GetItemInfo`
when available and treats the stock sentinel `-1` as unlimited.

The build's generated [container contract](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua)
documents the bag slot record's `itemID` and `stackCount`. The generated
[item contract](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)
documents `C_Item.GetItemInfo` returning `sellPrice` in position 11.
The [profession UI](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ProfessionsTemplates/Blizzard_Professions.lua)
enumerates `C_TradeSkillUI.GetFilteredRecipeIDs` and reads `GetRecipeInfo`
and `GetRecipeCooldown`. The generated
[profession types](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/TradeSkillUITypesDocumentation.lua)
document learned status, reagent slots and output min/max. The current
profession filters affect coverage.

On 2026-11-28, `/foreverprofit snapshot` ran in the installed Forever client
on build 71139. The first run reported one known inventory and 34 known sell
prices. Innkeeper Skindle's merchant window reported 10 known and two unknown
purchase observations, and 44 known sell prices. After closing the window and
opening Leatherworking, the command reported 12 stale purchases, 56 known and
one unsupported or unavailable recipe, and 126 known sell prices. After adding
the separate reagent bag when present, redeploying the capture module and
running `/reload`, the command reported one known inventory and 40 known
sell prices with both windows closed. These checks used read-only capture.
Finite stock units for multi-item lots still require confirmation. Auction,
SavedVariables and transaction APIs are outside M2.

## M3 recommendation scheduling

The installed Forever executable reports `1.60.1.71139`. The installed
ForeverLootSparkles addon uses `Frame:SetScript("OnUpdate", callback)` in
`ForeverLootSparkles.lua`. ForeverProfit uses the same frame callback pattern
to advance the planner and removes the handler when search completes. Item
names use the existing `C_Item.GetItemInfo` call, with an item ID fallback.

### M3 live smoke

On 2026-11-28, the reviewed addon ran in the installed Forever client on
build 71139. The chat command showed the search message before the results.
All three runs reported `Best valued plan found (attempt_limit)`.

| Open window | Observed result |
| --- | --- |
| Neither | One known inventory, 40 known sell prices, zero profit and cash change, and no recommended actions. |
| Innkeeper Skindle | 10 known and two unknown purchase offers, 50 known sell prices, zero profit and cash change, and no recommended actions. |
| Leatherworking after closing the merchant | The snapshot reported 12 stale purchase offers, 56 known recipes, one unknown recipe (`recipe_unavailable_or_unsupported`) and 127 known sell prices. The plan showed 56 one-craft assumptions and no capped recipes, estimated 476 copper profit and 17,236 copper cash gain, and listed crafting Hillman's Leather Gloves and Hillman's Cloak followed by sales. |

The view included coverage, snapshot limits and refresh guidance with an
empty plan. The Leatherworking plan included sales of already-owned items
under the positive-profit cash tie-break. No recommended actions were
executed and no Lua error was visible during the smoke test.

## M4 auction replication

The installed Forever executable reports `1.60.1.71139`. The Forever
[generated auction contract](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua)
documents the full-house `C_AuctionHouse.ReplicateItems` request and the
`REPLICATE_ITEM_LIST_UPDATE` event. It exposes the replicated row count,
item links and row fields including stack quantity, minimum bid, buyout,
current bid, auction status and item ID. The
[item buy UI](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseItemBuyFrame.lua)
uses a listing's total buyout for selecting an individual auction.

The addon requests replication only from the slash command with the auction
house open. Its 15-minute interval is a local request limit. It does not
measure the server's cooldown. There are no automatic retries. The adapter
reads up to 100 rows per frame and stops on close, result replacement,
timeout or the 100,000-row limit. The first live attempt in Booty Bay on
build 71139 reported 41,467 rows. Another replication-list update arrived
during the read. The initial implementation ended with 80 listings out of
100 rows read. The revised adapter keeps reading across same-count updates
and makes one bounded local read pass over unavailable rows after allowing the cache
to fill. Complete means all reported rows were read and normalized
successfully. A secure post-hook detects another addon's replication request
through the public function and ends the scan as partial. Replication
updates carry no request ID.

After `/reload`, the initial partial result was present in the written
SavedVariables. A second command during the local cooldown printed
`ForeverProfit auction | wait 341 seconds`.

After the cooldown, the revised adapter read all 42,616 rows in Booty Bay,
saved 35,241 listings and marked the scan partial because 7,375 rows
remained unavailable or unsupported. The written SavedVariables after
`/reload` contained both observations, including 11,519 individually
purchased listings and 23,722 commodity listings from the revised scan.
`/foreverprofit auction history` reported `saved=2 | last=partial` and
35,241 listings in Booty Bay after reload.

The original version 1 account-wide history kept four scans. Each recorded the
market scope, location, build, source, request timestamp, response timestamp
when available, coverage and individual listings. The live client returned
an empty realm name, so version 1 fell back to the current character's
opaque ID as its scope. Row indexes are positions within a scan.
Identical listings at distinct positions retain their multiplicity.

The offer lookup uses the newest scan in scope and requires an explicit
maximum age. Price tiers count whole lots of the same size and buyout.
A zero buyout denotes a bid-only listing. The adapter consults
`GetItemKeyInfo` for the commodity flag. In the saved live scan, all 15,607
positive-price commodity rows with quantity greater than one had a buyout
evenly divisible by quantity. One Linen Cloth row contained 22 units for
5,170 copper. This matches the total-buyout interpretation described by the
[Forever Arbitrage addon](https://github.com/derek-etherton/Arbitrage#data-pipeline).
Commodity tiers sum quantities at the exact per-unit price derived from
the total buyout. Replaying the saved live scan through the final Lua 5.1
normalizer accepted all 35,241 saved listings and found 138 Linen Cloth
at 235 copper per unit. History carries no inferred sales.

### PR #11 review follow-up

**Market connectivity is unknown.** The generated Forever auction contract
does not expose a backend market ID with the replication response.
Blizzard's [Forever ruleset announcement](https://worldofwarcraft.blizzard.com/en-us/news/24302070)
explains where characters can group. The successful in-game evidence above
comes from one auctioneer in Booty Bay and cannot establish connectivity
between auctioneers, factions, rulesets, or regions. Public forum reports
about market connectivity do not establish the mapping from the in-game
auctioneer to a backend market.

Version 2 scopes lookups to the observed auction interaction using the
player and auctioneer unit GUIDs as opaque identifiers, the auctioneer name,
zone, and minimap location. It takes these fields from the open interaction,
with no target fallback. A missing field leaves scope unknown and the scan
available for diagnostics only. Different observed venue contexts do not
share price lookups. Outside the auction interface, a caller must supply an
explicit matching scope. A scope might change if the client changes the
reported name, location, or auctioneer GUID.

Item lookup and tier grouping use the full observed item payload, retaining
variant information instead of pooling by base ID. Distinct payloads remain
distinct even if some fields turn out to be UI context. Missing or unsupported
payloads are counted as rejections.

**Coverage and consistency are independent.** Complete coverage means every
reported index was read and normalized. There is no exposed replication
request ID, immutable snapshot ID, or generation counter. Same-count list
updates might refresh the cache or replace results without detection, so
consistency and request attribution remain unknown even with full coverage.
An observed replacement or competing request invalidates the result for
price lookups. Rows and rejections remain available for diagnostics. The
module exposes price observations and does not certify executable stock.

Version 2 validates scan IDs, provenance, timestamps, counts, row payloads,
rejection indexes, and coverage and consistency invariants before exposing
stored scans. It keeps the last four scans under
`ForeverProfitAuctionHistoryV2`. Version 1 remains in its original
SavedVariables field. Its broader scope cannot establish which venue
provided a quote. Invalid or unsupported version 2 data stays untouched.

The history report counts each rejected index under its last observed
reason after one local reread. The pre-review 7,375 rejected rows are known
only as an aggregate because version 1 did not record their reasons.
The reviewed normalizer accepted all 35,241 previously saved rows on Lua
5.1.5 and identified 4,649 distinct item payloads.
The readiness call reports readiness for throttled messages. Full
replication's remaining server cooldown is still unknown to the adapter.

### Stormwind live follow-up

On 2026-11-28, a read-only scan at Auctioneer Jaxon in Stormwind City,
Trade District, on build 71139 reported 273,060 rows. The 100,000-row cap
stopped the read at 100,000. The addon retained 72,980 listings and reported
`missing_item_link` for all 27,020 rejected indexes after rereading them.
The other 173,060 indexes were outside the read cap. Coverage was partial
and consistency was unknown. After `/reload`, the v2 validator accepted
the saved scan, including the observed auctioneer and location. The legacy
Booty Bay history remained available for comparison.

The Booty Bay response arrived 1,011 seconds earlier and reported 42,616
rows. Comparing the saved rows by exact item payload, purchase kind,
quantity, buyout, minimum bid and current bid yielded 822 matches, with
multiplicity limited by the smaller count for each tuple. The samples were
taken at different times, both had partial coverage, and replication did
not expose listing IDs. The count difference and tuple overlap therefore
leave backend connectivity unknown. The Stormwind rejection breakdown
describes this scan. The reason breakdown for the 7,375 Booty Bay
rejections remains unavailable.

## M5 item market queries

The provider adds no new game API calls. The installed Forever executable
reports 1.60.1.71139. The item query and local provider boundary are covered by
standalone fixtures. Live verification of the provider against saved Forever
history and verification of AHledger's client API are pending.

## M6 Opportunities window

The window reuses the M2 profession and carried-inventory capture and the M4
read-only auction history. The client adapter asks `C_Item.GetItemInfo` for the
display name and item link and requires an exact match to the recorded auction
variant. Missing links or unmatched variants leave auction prices unavailable.
The active venue is used while the auction interface is open. Otherwise the
latest saved venue is displayed and used as a single market context.

The frame, item-link matching and real Leatherworking recipe rendering need a
live smoke test in Forever. Standalone UI fixtures drive slash-command entry,
recipe selection, missing reagents without a merchant window, and price and
quantity edits. Fee and refundable deposit rules are pending verification.
The user explicitly applies entered assumptions before the UI uses them.
The UI has no confirmed own sales or active listing observations.

A standalone Lua 5.1.5 replay of the installed client's latest saved V2
auction scan produced current prices and lot tiers for ten sampled exact
variants at the original observation time. The scan had partial coverage.
