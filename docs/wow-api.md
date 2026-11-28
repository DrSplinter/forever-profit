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

Recipe, inventory, merchant, auction, SavedVariables and transaction APIs are
pending verification as their features are developed.
