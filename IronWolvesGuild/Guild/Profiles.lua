local ADDON, IWL = ...
local P = {}
IWL.Profiles = P
local function now() return (time and time()) or 0 end
function P:Init()
    IronWolvesGuildDB = IronWolvesGuildDB or {}
    local db = IronWolvesGuildDB
    db.settings = db.settings or { showOffline = true }
    db.profiles = db.profiles or {}
    self.db = db
    -- Explicit false is respected; existing installations default to enabled.
    if db.settings.autoProfessionRefresh == nil then db.settings.autoProfessionRefresh = true end
    if db.settings.shareProfessions == nil then db.settings.shareProfessions = true end
end
function P:Get(name)
    if not self.db then self:Init() end
    return self.db.profiles[IWL:Norm(name) or ""]
end
function P:Own()
    local name = UnitName and UnitName("player")
    if not name then return nil end
    if not self.db then self:Init() end
    local key=IWL:Norm(name)
    self.db.profiles[key]=self.db.profiles[key] or {}
    return self.db.profiles[key]
end
function P:SetAbout(value)
    if not IWL:IsIronWolvesMember() then return false end
    local profile=self:Own()
    if not profile then return false end
    profile.about=tostring(value or ""):sub(1,500)
    profile.updated=now()
    return true
end
-- Local client reads only. Never broadcast professions without a separately
-- reviewed, authenticated synchronization implementation.
P.REFRESH_SECONDS = 3600
function P:Settings()
    if not self.db then self:Init() end
    return self.db.settings
end
function P:SetAutoRefresh(enabled)
    self:Settings().autoProfessionRefresh = enabled and true or false
end
function P:SetSharing(enabled)
    self:Settings().shareProfessions = enabled and true or false
end
function P:RefreshIfDue()
    if not IWL:IsIronWolvesMember() or not self:Settings().autoProfessionRefresh then return end
    local profile=self:Own()
    if not profile then return end
    local current=now()
    if current==0 then return end
    if profile.professionsUpdated and current-profile.professionsUpdated < self.REFRESH_SECONDS then return end
    -- Failure backoff prevents repeated attempts on clients without the API.
    if self.lastFailedAt and current-self.lastFailedAt < 300 then return end
    local ok=self:CaptureSnapshot()
    if not ok then self.lastFailedAt=current else self.lastFailedAt=nil end
end
function P:StartAutoRefresh()
    if self.refreshFrame then return end
    local f=CreateFrame("Frame")
    self.refreshFrame=f
    self.elapsed=55
    self.initialCapture=false
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("SKILL_LINES_CHANGED")
    f:SetScript("OnEvent",function()
        -- Client profession information may not be populated immediately.
        self.elapsed=50
        self.initialCapture=false
    end)
    f:SetScript("OnUpdate",function(_,dt)
        self.elapsed=(self.elapsed or 0)+dt
        if self.elapsed>=60 then
            self.elapsed=0
            if not self.initialCapture then
                self.initialCapture=true
                if IWL:IsIronWolvesMember() then self:CaptureSnapshot() end
            else
                self:RefreshIfDue()
            end
        end
    end)
end
-- No recipe scans, no automatic broadcast, and no inferred account/alt links.
function P:CaptureProfessions()
    if not IWL:IsIronWolvesMember() then return false,"Not an Iron Wolves member" end
    local profile=self:Own()
    if not profile then return false,"Character not available" end
    if type(GetProfessions)~="function" or type(GetProfessionInfo)~="function" then
        return false,"Profession API unavailable on this client"
    end
    local ok,a,b,c,d,e=pcall(GetProfessions)
    if not ok then return false,"Unable to read profession slots" end
    local results={}
    for _,slot in ipairs({a,b,c,d,e}) do
        if type(slot)=="number" and slot>0 then
            local good,name,icon,skill,maxSkill=pcall(GetProfessionInfo,slot)
            if good and type(name)=="string" and name~="" then
                results[#results+1]={name=name,skill=tonumber(skill) or 0,maxSkill=tonumber(maxSkill) or 0}
            end
        end
    end
    profile.professions=results
    profile.professionsUpdated=now()
    return true,#results
end
-- Capture a local snapshot of the logged-in character; never claim this is live for other players.
function P:CaptureSnapshot()
    if not IWL:IsIronWolvesMember() then return false,"Not an Iron Wolves member" end
    local profile=self:Own()
    if not profile then return false,"Character not available" end
    local equipment={}
    for slot=1,19 do
        local link=GetInventoryItemLink and GetInventoryItemLink("player",slot)
        if link then
            local texture=GetInventoryItemTexture and GetInventoryItemTexture("player",slot)
            local _,_,_,quality=IWL.GearQuality:Resolve("player",slot,link,nil)
            equipment[slot]={link=link,icon=texture,quality=quality}
        end
    end
    profile.equipment=equipment
    profile.gearUpdated=now()
    profile.level=UnitLevel and UnitLevel("player") or nil
    profile.class=UnitClass and UnitClass("player") or nil
    local ok,count=self:CaptureProfessions()
    profile.snapshotUpdated=now()
    return true,ok and ("Profile and "..tostring(count).." professions refreshed") or "Gear refreshed; professions unavailable: "..tostring(count)
end
function P:ProfessionText(profile)
    if not profile or not profile.professionsUpdated then return "Not published on this client." end
    local out={}
    for _,entry in ipairs(profile.professions or {}) do
        out[#out+1]=tostring(entry.name).."  "..tostring(entry.skill).."/"..tostring(entry.maxSkill)
    end
    if #out==0 then out[1]="No professions found." end
    out[#out+1]="Last captured: "..(date and date("%Y-%m-%d %H:%M",profile.professionsUpdated) or "unknown")
    return table.concat(out,"\n")
end
