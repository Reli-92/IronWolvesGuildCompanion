Iron Wolves Guild Companion v0.8.5

IMPORTANT MIGRATION:
1. Exit WoW Forever. Back up WTF/Account/<account>/SavedVariables/IronWolvesLoot.lua and .lua.bak.
2. Install IronWolvesGuild into Interface/AddOns.
3. Keep the OLD IronWolvesLoot addon installed and ENABLED for the FIRST login after installing this build, so its existing IronWolvesLootDB SavedVariables load.
4. Both addons may register /iwl and compete during that first login. Do not distribute loot during migration.
5. After login, /reload and then exit the game normally so IronWolvesGuild can save IronWolvesLootDB under its own SavedVariables ownership.
6. Verify WTF/Account/<account>/SavedVariables/IronWolvesGuild.lua contains IronWolvesLootDB and its history/pity tables. Only then disable or remove the old IronWolvesLoot addon and restart.
7. DO NOT delete the original IronWolvesLoot.lua backup until data is verified.

Commands: /iwg or /ironwolves opens Guild Companion; /iwl opens legacy loot manager.
Open Guild Companion with J. Use /iwl pity for personal item pity.

The WoW client does not provide verified account/main-alt ownership via its guild roster. Profiles are read-only character records in Phase 1.
Guild rank index 0,1,2 permissions inherited from tested v0.2.6.
No direct website or Iron Herald synchronization.
WoW Forever client testing is required. Do not use for live loot until tested.


Version 0.8.5

Hall of Fame > Bounties is a guild PvP board. Any guild member can post a bounty
with a reward and optional zone. Target or mouse over an opposing-faction player
once per session, then enter their name or use Use target. A bounty stays open
for seven days. Members can submit a short claim note. The person who posted the
bounty can approve a claim or cancel it.
Rewards are delivered manually in game. Show history includes closed and expired
bounties from the past 30 days. The board syncs with guildmates on this version.

Version 0.8.4

Members shows the Companion version reported by online guildmates. Orange means
an older release and green means current or newer. A blank means no recent report.

Version 0.8.3

Use J to open the guild window. Games and Loot / Raid use the same panels as Overview.
My Pity lists recorded items and current bonuses. My Loot History shows your awards.
Officers can open Guild Loot History and export either history view to CSV.
Guild history includes saved awards and records received from online loot officers.
An online loot officer can send up to 100 recent awards per history sync request.

In Loot / Raid > Raid Teams, officers can create teams and manage guild characters on each roster.
In Attendance, select a team and choose Record current raid while in a raid group.
The record saves present and absent members of the selected team at that moment.
Hover over a record to see the names. Earlier records opens locally saved unassigned attendance.
Team changes and new attendance sync between guild members on v0.8.3. When opening
these views, online officers can share saved teams and up to 30 recent attendance records each.

PvP stats are in Hall of Fame. The Events tab uses the in-game calendar.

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
