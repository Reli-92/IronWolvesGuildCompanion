Iron Wolves Guild Companion v0.3.0-beta

IMPORTANT MIGRATION:
1. Exit WoW Forever. Back up WTF/Account/<account>/SavedVariables/IronWolvesLoot.lua and .lua.bak.
2. Install IronWolvesGuild into Interface/AddOns.
3. Keep the OLD IronWolvesLoot addon installed and ENABLED for the FIRST login after installing this build, so its existing IronWolvesLootDB SavedVariables load.
4. Both addons may register /iwl and compete during that first login. Do not distribute loot during migration.
5. After login, /reload and then exit the game normally so IronWolvesGuild can save IronWolvesLootDB under its own SavedVariables ownership.
6. Verify WTF/Account/<account>/SavedVariables/IronWolvesGuild.lua contains IronWolvesLootDB and its history/pity tables. Only then disable or remove the old IronWolvesLoot addon and restart.
7. DO NOT delete the original IronWolvesLoot.lua backup until data is verified.

Commands: /iwg or /ironwolves opens Guild Companion; /iwl opens legacy loot manager.
Minimap left-click opens Guild Companion; right-click shows Item Pity.

The WoW client does not provide verified account/main-alt ownership via its guild roster. Profiles are read-only character records in Phase 1.
Guild rank index 0,1,2 permissions inherited from tested v0.2.6.
No direct website or Iron Herald synchronization.
WoW Forever client testing is required. Do not use for live loot until tested.


PvP MODULE - v0.3.2 beta
/iwg pvp - open the PvP window
/iwpvp - open the PvP window
/iwg pvp diagnostic - inspect available PvP APIs
/iwg pvp event Event Name ; Character - guild rank 1-3 officer records LOCAL attendance

World PvP and battleground historical statistics are intentionally marked unavailable until the WoW Forever client exposes validated data. Lifetime HK, when available, is not split by mode. Event records are local to this client, NOT synchronized or authoritative guild-wide. This beta does not modify loot data. The Frostforged crest is derived from the exact user-supplied image.


0.3.3 Beta - Optional Overlord Forever integration
- World PvP tab reads Overlord.Leaderboard:GetGuildMembers and GetGuildRating read-only.
- Requires Overlord to be installed and its leaderboard indexes to have finished rebuilding.
- Only currently cached guild roster names are displayed; refresh roster if missing.
- Overlord campaign kills are not lifetime honorable kills or battleground kills.
- No direct Guilds of WoW web/API access from WoW Lua. A separate authorized sync bridge is future work.
- Existing loot saved variables and addon modules are preserved.
- Install alongside Overlord; do not replace Overlord with this addon.

0.3.4.1 Beta: Fix PvP tab click Lua error caused by boolean concatenation in World PvP summary. Preserves SavedVariables and Overlord integration.

0.3.4.3 Beta: Black and gold UI overhaul. Original uploaded Iron Wolves crest. Opaque dashboard and PvP frames. Existing Overlord/loot logic retained.

0.3.4.4: explicit dashboard close button (Escape supported), mouse wheel roster navigation, gold/black Loot Manager skin. No changes to roll or pity rules.

0.3.5.0-beta: Guilds of WoW Events/Teams read-only snapshot integration. The embedded export is dated; updating Guilds of WoW separately does not refresh this snapshot. No GoW API keys or addon internals are accessed.


v0.4.6 Beta - Member Profiles & Professions
- Roster detail card with character information and member bio.
- The logged-in character can edit their own local bio and explicitly capture professions (name and skill level only).
- No recipe collection, automatic sharing, alt linking, or claims of remote profile freshness.
- Future guild synchronization requires a separate opt-in, authenticated/validated protocol.

0.4.6.4 Beta: Replaced unsupported Unicode roster status markers with a bundled circular TGA texture, tinted green/yellow/red for online/away/offline.


v0.4.6.5 Beta — Search Focus Hotfix
- Prevent Roster and Settings search EditBoxes from being hidden during every live-filter refresh.
- Preserves keyboard focus while typing, so WoW action bindings should not fire between keystrokes.
- Tab changes and closing the window still release focus through the existing OnHide handlers.
- Preserves colored roster status dots and existing settings.
