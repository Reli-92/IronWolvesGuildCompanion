-- Modified integration for Iron Wolves Guild Companion, 2026-11-28. GPL-3.0-or-later.
local _, root = ...
local ns = root.GuildInterface
local W, UI = ns.Widgets, ns.UI
local function addon() return _G.IronWolvesLoot end
local function allowed() local a=addon(); return a and a:IsIronWolvesMember() end
local function build(title, description, actions)
 return function(panel)
  local heading=W.Text(panel,'GameFontNormalLarge'); heading:SetPoint('TOPLEFT',18,-18); heading:SetText(title)
  local desc=W.Text(panel,'GameFontHighlight'); desc:SetPoint('TOPLEFT',heading,'BOTTOMLEFT',0,-12); desc:SetText(description)
  local buttons={}
  for i,action in ipairs(actions) do
   local b=W.Button(panel,action[1],function()
    local a=addon(); if not allowed() then return end
    if action[3] and not a.Permissions:Can(action[3]) then return end
    action[2](a)
   end,210)
   b:SetPoint('TOPLEFT',18,-85-(i-1)*36); buttons[i]=b
  end
  local view={}
  function view:Refresh()
   local a=addon(); for i,action in ipairs(actions) do
    buttons[i]:SetShown(not not (allowed() and (not action[3] or a.Permissions:Can(action[3]))))
   end
   desc:SetText(allowed() and description or 'Available only to Iron Wolves members.')
  end
  return view
 end
end
ns.L.TAB_IWL_GAMES='Games'; ns.L.TAB_IWL_RAID='Loot / Raid'; ns.L.TAB_IWL_PVP='PvP'; ns.L.TAB_IWL_REQUESTS='Requests'
UI.RegisterTab('iwlgames',11,'TAB_IWL_GAMES',build('Guild Games','Play the original Iron Wolves games and compete for guild scores.',{
 {'Gem Blast',function(a) a.Games:ToggleGemGame(true) end},
 {'Gem Blast leaderboard',function(a) a.Games:ToggleGemLeaderboard() end},
 {'Iron Mines',function(a) a.Games:ToggleMinesweeper(true) end},
 {'Wolf Solitaire',function(a) a.Games:ToggleSolitaire(true) end},
}))
UI.RegisterTab('iwlraid',12,'TAB_IWL_RAID',build('Loot / Raid','Iron Wolves loot rules, raid teams and attendance.',{
 {'Loot Manager',function(a) a.UI:Show() end,'loot_manage'},
 {'My item pity',function(a) a.UI:ShowPity() end},
 {'Loot history',function(a) a.UI:ShowHistory() end},
 {'Guild raid teams',function(a) a.GoW:Show('Teams') end},
 {'Guilds of WoW events',function(a) a.GoW:Show('Events') end},
 {'Record raid attendance',function(a) a.Management:Attendance('Raid') end,'activity_manage'},
 {'Attendance and diagnostics',function(a) a.Management:Show() end,'officer_dashboard'},
}))
UI.RegisterTab('iwlpvp',13,'TAB_IWL_PVP',build('Guild PvP','World PvP and battleground statistics.',{{'PvP leaderboards',function(a) a.PvP:ShowUI() end}}))
UI.RegisterTab('iwlrequests',14,'TAB_IWL_REQUESTS',build('Guild Requests','Ask guildmates for assistance.',{{'Open guild requests',function(a) a.GuildUI:OpenPage('Requests') end}}))
