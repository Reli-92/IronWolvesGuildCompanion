local ADDON, IWL = ...
local R = {}
IWL.GuildRoster = R
R.members = {}
R.ready = false
R.pendingRequest = false
local rosterRetryFrame
local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end
function R:Refresh()
    if not IWL:IsIronWolvesMember() then self.members={};self.ready=false;return end
    local out = {}
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local n = GetNumGuildMembers() or 0
        for i=1,n do
            local name, rank, rankIndex, level, class, zone, note, officerNote, online, status, classFileName = GetGuildRosterInfo(i)
            if name and name ~= "" then
                out[#out+1] = {name=name, rank=rank or "Unknown", index=rankIndex, level=level or 0,
                    class=class or "", classFile=classFileName, zone=zone or "", online=online and true or false,
                    -- GuildRosterInfo status: 1 = AFK, 2 = DND on supported clients.
                    -- DND is shown as Away in the requested three-state roster.
                    away=(online and (status == 1 or status == 2 or status == "AFK" or status == "DND")) and true or false}
            end
        end
    end
    table.sort(out,function(a,b) if a.online ~= b.online then return a.online end return a.name:lower()<b.name:lower() end)
    self.members = out
    self.ready = #out > 0
    if IWL.GuildUI then IWL.GuildUI:Refresh() end
end
-- GuildRoster() can be protected on some WoW Forever client builds.
-- Never invoke it while in combat; reuse the cached roster until combat ends.
function R:Request()
    if InCombat() then
        self.pendingRequest = true
        if not rosterRetryFrame and CreateFrame then
            rosterRetryFrame = CreateFrame("Frame")
            rosterRetryFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
            rosterRetryFrame:SetScript("OnEvent", function()
                if R.pendingRequest then
                    R.pendingRequest = false
                    R:Request()
                end
            end)
        end
        return
    end
    self.pendingRequest = false
    if self.lastRequest and time()-self.lastRequest<60 then return end
    self.lastRequest=time()
    if GuildRoster and IsInGuild and IsInGuild() then
        local ok = pcall(GuildRoster)
        if not ok then
            -- A failed request must not stop the Companion UI from rendering.
            -- Do not repeatedly retry a protected API during the same refresh.
        end
    end
    self:Refresh()
end
function R:Counts()
    local online,officers=0,0
    for _,m in ipairs(self.members) do
        if m.online then online=online+1 end
        if type(m.index)=="number" and m.index<=3 then officers=officers+1 end
    end
    return #self.members,online,officers
end
