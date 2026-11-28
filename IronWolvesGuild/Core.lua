local ADDON, IWL = ...
_G.IronWolvesLoot = IWL
IWL.events = {}
-- Strict, fail-closed membership. Guild identity is never inferred from roster notes.
function IWL:IsIronWolvesMember()
    if not IsInGuild or not IsInGuild() or not GetGuildInfo then return false end
    local ok, guild = pcall(GetGuildInfo, "player")
    return ok and type(guild)=="string" and guild:lower()=="iron wolves"
end
function IWL:RequireIronWolves()
    if self:IsIronWolvesMember() then return true end
    if self.GuildUI and self.GuildUI.Hide then self.GuildUI:Hide() end
    if self.UI and self.UI.Hide then pcall(self.UI.Hide,self.UI) end
    if self.Print then self:Print("Guild Companion is available only to characters in The Iron Wolves guild.") end
    return false
end
local C = IWL.Config

function IWL:Print(...)
    print("|cff4fb3ffIron Wolves Loot:|r", ...)
end

-- Canonical character name: no realm, ASCII names get Capitalised.
function IWL:Norm(name)
    if type(name) ~= "string" or name == "" then return nil end
    local ok, short = pcall(Ambiguate, name, "none")
    if ok and short and short ~= "" then name = short end
    if not name:find("[\128-\255]") then
        name = name:sub(1, 1):upper() .. name:sub(2):lower()
    end
    return name
end

-- WoW Forever guild roster may show a character surname while UnitName("player")
-- returns the first name. Only resolve this alias when it is unique in the
-- current guild roster; never use it to grant officer privileges.
function IWL:IsOwnRosterCharacter(rosterName)
    local me = UnitName and UnitName("player")
    if not me or not rosterName or not self:IsIronWolvesMember() then return false end
    if self:Norm(rosterName) == self:Norm(me) then return true end
    local first = rosterName:match("^(%S+)%s+%S+")
    if not first or self:Norm(first) ~= self:Norm(me) then return false end
    local matches = 0
    local members = self.GuildRoster and self.GuildRoster.members or {}
    for _, member in ipairs(members) do
        if member.name and self:Norm(member.name:match("^(%S+)") or "") == self:Norm(me) then
            matches = matches + 1
        end
    end
    return matches == 1
end

function IWL:ValidItem(itemID)
    return type(itemID) == "number" and itemID > 0 and itemID == math.floor(itemID)
end

function IWL:Me()
    return self:Norm(UnitName("player"))
end

-- Guild ranks are zero-indexed in the WoW API: 0=rank 1, 1=rank 2, 2=rank 3.
-- Never use an arbitrary group member's claimed rank as authority.
-- Guild ranks are zero based. Rank 0=King/Queen, 1=Warden, 2=Lord.
-- Guild roster can be stale immediately after entering the world; never assume
-- a missing roster entry means the member has no officer rank.
function IWL:GuildRankIndex(name)
    name = self:Norm(name)
    if not name or not IsInGuild or not IsInGuild() then return nil end

    -- A party/raid unit is a more direct source than a guild roster cache.
    -- GetGuildInfo(unit) returns guildName, guildRankName, guildRankIndex.
    if GetGuildInfo then
        for _, unit in ipairs(self:GetGroupUnits()) do
            if UnitExists and UnitExists(unit) and self:Norm(UnitName(unit)) == name then
                local guild, _, idx = GetGuildInfo(unit)
                local myGuild = GetGuildInfo("player")
                if guild and myGuild and guild == myGuild and type(idx) == "number" then
                    return idx
                end
            end
        end
    end

    -- GuildRosterInfo uses a cached roster and can initially be incomplete.
    -- Only accept an exact normalized character name, never a prefix match.
    if not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    local count = GetNumGuildMembers() or 0
    for i = 1, count do
        local member, _, idx = GetGuildRosterInfo(i)
        if member and self:Norm(member) == name and type(idx) == "number" then
            return idx
        end
    end
    return nil
end

function IWL:IsGuildOfficer(name)
    local idx = self:GuildRankIndex(name)
    return idx ~= nil and idx >= 0 and idx <= 3
end

function IWL:GuildRankLabel(name)
    local idx = self:GuildRankIndex(name)
    if idx == nil then return "rank unavailable" end
    if GuildControlGetRankName then
        local label = GuildControlGetRankName(idx + 1)
        if label and label ~= "" then return label end
    end
    return "Guild rank " .. tostring(idx + 1)
end

function IWL:LootMethodDiagnostics()
    if type(GetLootMethod) ~= "function" then return nil, nil, nil, "GetLootMethod unavailable" end
    local ok, method, partyMaster, raidMaster = pcall(GetLootMethod)
    if not ok then return nil, nil, nil, tostring(method) end
    return method, partyMaster, raidMaster, nil
end

-- Read both supported client APIs. Do not assume a numeric enum value.
function IWL:ForeverLootMethodDiagnostics()
    if not (C_PartyInfo and type(C_PartyInfo.GetLootMethod) == "function") then
        return nil, nil, "C_PartyInfo.GetLootMethod unavailable"
    end
    local ok, method, master = pcall(C_PartyInfo.GetLootMethod)
    if not ok then return nil, nil, tostring(method) end
    return method, master, nil
end

local function IsMasterValue(value)
    if type(value) == "string" then
        local normalized = value:lower():gsub("[%s_%-]", "")
        return normalized == "master" or normalized == "masterlooter" or normalized == "masterloot"
    end
    if type(value) == "number" and Enum and type(Enum.LootMethod) == "table" then
        for key, enumValue in pairs(Enum.LootMethod) do
            if type(key) == "string" and IsMasterValue(key) and enumValue == value then return true end
        end
    end
    return false
end

function IWL:MasterLootActive()
    local modern = self:ForeverLootMethodDiagnostics()
    if IsMasterValue(modern) then return true end
    local legacy = self:LootMethodDiagnostics()
    return IsMasterValue(legacy)
end

function IWL:MinimumQuality()
    return (self.db and self.db.minQuality) or 3
end

function IWL:ItemQuality(itemLink)
    if type(itemLink) ~= "string" then return nil end
    if type(GetItemInfo) == "function" then
        local ok, _, _, quality = pcall(GetItemInfo, itemLink)
        if ok and type(quality) == "number" then return quality end
    end
    -- Item links carry the display rarity even when item metadata is not cached.
    local hex = itemLink:match("|c[fF][fF](%x%x%x%x%x%x)")
    local colors = { ["9d9d9d"]=0, ["ffffff"]=1, ["1eff00"]=2,
                     ["0070dd"]=3, ["a335ee"]=4, ["ff8000"]=5,
                     ["e6cc80"]=6 }
    return hex and colors[hex:lower()] or nil
end

function IWL:IsLeader(name)
    local idx = self:GuildRankIndex(name)
    return idx == 0 or idx == 1
end

function IWL:IsOfficer(name)
    return self:IsGuildOfficer(name or self:Me())
end

function IWL:IsCouncil(name)
    name = self:Norm(name)
    return name and self.db and self.db.council and self.db.council[name] == true or false
end

function IWL:CanManageEligibility(name)
    return self:GuildRankIndex(name) == 0 or (self:IsOfficer(name) and self:IsCouncil(name))
end

function IWL:RequireCouncil()
    if self:CanManageEligibility(self:Me()) then return true end
    self:Print("Only the selected Loot Council or guild leadership can change eligibility.")
    return false
end

function IWL:RequireOfficer()
    if self:CanManageEligibility(self:Me()) then return true end
    self:Print("Only the Iron King or appointed Loot Council members can do that. Guild leadership publishes the officer list.")
    return false
end

function IWL:RequireLeader()
    if self:IsLeader(self:Me()) then return true end
    self:Print("Only guild leadership can do that.")
    return false
end

-- Every administrative change to loot/pity records is logged (handbook: audit logging).
function IWL:Audit(action, fields)
    local e = { time = time(), by = self:Me(), action = action }
    for k, v in pairs(fields or {}) do e[k] = v end
    table.insert(self.db.audit, e)
end

function IWL:ItemIDFromLink(link)
    if type(link) ~= "string" then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

function IWL:ItemDisplay(itemID)
    local link = self.db.items[itemID]
    if link then return link end
    local name
    if C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(itemID) end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    return name or ("Item " .. itemID)
end

-- Group helpers ------------------------------------------------------------

function IWL:GetGroupUnits()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
    elseif IsInGroup() then
        units[1] = "player"
        for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
    else
        units[1] = "player"
    end
    return units
end

function IWL:GetGroupNames()
    local names = {}
    for _, unit in ipairs(self:GetGroupUnits()) do
        local n = UnitName(unit)
        if n then names[#names + 1] = self:Norm(n) end
    end
    table.sort(names)
    return names
end

-- true / false, or nil when the player is not in the group (unknown).
function IWL:IsGuildMemberName(name)
    if not self:IsIronWolvesMember() or type(name)~="string" then return false end
    local key=self:Norm(name);local matches=0
    for _,m in ipairs(self.GuildRoster and self.GuildRoster.members or {}) do
        if self:Norm(m.name)==key then return true end
        if self:Norm(m.name:match("^(%S+)"))==key then matches=matches+1 end
    end
    return matches==1
end

function IWL:Announce(text)
    local channel = (IsInRaid() and "RAID") or (IsInGroup() and "PARTY") or nil
    if channel then
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        local ok = pcall(send, text, channel)
        if ok then return end
    end
    self:Print(text)
end

-- Saved variables ----------------------------------------------------------

local function InitDB()
    IronWolvesLootDB = IronWolvesLootDB or {}
    local db = IronWolvesLootDB
    db.version   = db.version or 1
    db.council   = db.council or {}   -- local selected council; not yet synchronized
    db.officers  = db.officers or {}    -- [name] = true
    db.guests    = db.guests or {}      -- [name] = true  (not an Iron Wolves member)
    db.guestPity = db.guestPity or {}   -- [name] = true  (leadership-authorized guest pity)
    db.pity      = db.pity or {}        -- [itemID][name] = bonus
    db.items     = db.items or {}       -- [itemID] = item link (display only)
    db.history   = db.history or {}     -- confirmed awards
    db.audit     = db.audit or {}       -- administrative audit log
    db.minQuality = tonumber(db.minQuality) or 3
    db.promptEnabled = db.promptEnabled ~= false -- ask when entering a dungeon or raid
    db.minimapAngle = tonumber(db.minimapAngle) or 225
    db.session   = db.session           -- current roll session (survives /reload)
    for _, n in ipairs(C.DEFAULT_OFFICERS) do
        local k = IWL:Norm(n)
        if k then db.officers[k] = true end
    end
    IWL.db = db
end

-- Events -------------------------------------------------------------------

local frame = CreateFrame("Frame")
-- Deadlines must expire even when the officer closes the Loot Manager UI.
local interestTick=0
frame:SetScript("OnUpdate",function(_,elapsed)
    interestTick=interestTick+elapsed
    if interestTick<0.5 then return end
    interestTick=0
    if IWL.db and IWL.Roll and IWL:IsIronWolvesMember() then
        IWL.Roll:CheckInterestDeadline()
    end
end)
frame:SetScript("OnEvent", function(_, event, ...)
    local handler = IWL.events[event]
    if event ~= "ADDON_LOADED" and event ~= "PLAYER_LOGIN" and not IWL:IsIronWolvesMember() then
        if IWL.GuildUI and IWL.GuildUI.Hide then IWL.GuildUI:Hide() end
        return
    end
    if handler then handler(IWL, ...) end
end)
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_SYSTEM", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "LOOT_OPENED", "LOOT_READY", "LOOT_SLOT_CHANGED", "LOOT_CLOSED" }) do
    frame:RegisterEvent(e)
end

function IWL.events:ADDON_LOADED(name)
    if name ~= ADDON then return end
    InitDB()
    self.Comms:Init()
    if self.ProfileSync then self.ProfileSync:Init() end
    if self.GuildPresence then self.GuildPresence:Init() end
    self.Roll:Resume()
    self:Print("Guild Companion v0.8.1 loaded. Type |cffffffff/iwl|r.")
end

function IWL.events:PLAYER_LOGIN()
    if not self:IsIronWolvesMember() then return end
    if self.Profiles and self.Profiles.StartAutoRefresh then self.Profiles:StartAutoRefresh() end
    if self.GuildRoster then self.GuildRoster:Request() end
    self.Comms:RequestSync()
    if self.GuildPresence and C_Timer and C_Timer.After then C_Timer.After(12,function() self.GuildPresence:Query() end) end
    -- Start one bounded sync cycle after login and repeat hourly. Never run per-frame requests.
    if not self.guildAutoSyncStarted and C_Timer and C_Timer.After then
        self.guildAutoSyncStarted=true
        local function cycle()
            if not IWL:IsIronWolvesMember() then return end
            if IWL.Management then IWL.Management:Sync() end
            C_Timer.After(3600,cycle)
        end
        C_Timer.After(20,cycle)
    end
    self.UI:InitMinimap()
    if self.MinimapBag then self.MinimapBag:Init() end
    self.UI:CheckInstancePrompt()
end

function IWL.events:CHAT_MSG_SYSTEM(text)
    self.Roll:OnSystemMessage(text)
end

function IWL.events:CHAT_MSG_ADDON(prefix, msg, channel, sender)
    if self.GuildPresence then self.GuildPresence:OnMessage(prefix,msg,channel,sender) end
    self.Comms:OnMessage(prefix, msg, channel, sender)
    if self.ProfileSync then self.ProfileSync:OnMessage(prefix,msg,channel,sender) end
    if self.GuildRequests then self.GuildRequests:OnMessage(prefix,msg,channel,sender) end
end

function IWL.events:GROUP_ROSTER_UPDATE()
    if self.GuildRoster then self.GuildRoster:Request() end
    self.UI:Refresh()
end

function IWL.events:PLAYER_ENTERING_WORLD()
    self.UI:CheckInstancePrompt()
    if self.MinimapBag and self.MinimapBag.Recover then self.MinimapBag:Recover() end
end

function IWL.events:ZONE_CHANGED_NEW_AREA()
    self.UI:CheckInstancePrompt()
end

function IWL.events:PLAYER_REGEN_ENABLED()
    self.UI:CheckInstancePrompt()
    if self.MinimapBag and self.MinimapBag.Recover then self.MinimapBag:Recover() end
end

function IWL.events:GUILD_ROSTER_UPDATE()
    if self.UI and self.UI.RefreshCouncil then self.UI:RefreshCouncil() end
    if self.UI and self.UI.Refresh then self.UI:Refresh() end
end

-- Loot window events are observed, not intercepted.
for _, eventName in ipairs({"LOOT_OPENED", "LOOT_READY", "LOOT_SLOT_CHANGED", "LOOT_CLOSED"}) do
    IWL.events[eventName] = function(self)
        if self.LootBridge then self.LootBridge:OnLootEvent(eventName) end
    end
end
