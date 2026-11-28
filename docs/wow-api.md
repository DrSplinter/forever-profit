# Client API evidence

Live smoke test status: pending.

## Installed client evidence

Observed on 2026-11-28 in the local World of Warcraft installation.

| Source | Observation |
| --- | --- |
| Installation-level `.build.info` | Product `wowf`, version `1.60.1.71139` |
| `_forever_/Wow.exe` file metadata | File version `1.60.1.71139` |
| TOCs for installed ForeverLootSparkles, ForeverDungeonJournal and ForeverBiS | All declare `## Interface: 16001`, used for the bootstrap TOC |
| Installed ForeverDungeonJournal `Core/Journal.lua` | Uses `local ADDON_NAME, FDJ = ...` for loader arguments |

The bootstrap checks the addon name and namespace passed by the TOC loader and
uses Lua 5.1-compatible syntax. Client dialect, runtime interface number,
loader argument behavior and availability of `require` remain pending live
observation.

## Live smoke checklist

1. With the client closed, deploy to the installed Forever client's
   `Interface/AddOns` directory using the command in the README.
2. Start Forever and verify that ForeverProfit appears in the AddOns list and
   is enabled without enabling out-of-date addons for this check.
3. Enter the world and run `/foreverprofit`. Expect a line beginning with
   `ForeverProfit loaded` and containing version, build, interface, Lua version
   and the type of `require`. Record the exact line and any Lua errors.
4. Run `/reload`, then `/foreverprofit` again. Verify the same report and
   record whether the addon loaded both times.
5. Update the evidence and status with observed results, including any
   difference from the TOC or local file metadata.

Recipe, inventory, merchant, auction, SavedVariables and transaction APIs are
pending verification as their features are developed.
