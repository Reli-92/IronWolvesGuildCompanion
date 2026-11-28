local ADDON, IWL = ...
-- Read-only bridge between the Forever loot window and the existing officer roll engine.
-- This does not attempt to call protected/undocumented Master Loot assignment APIs.
local Bridge = { drops = {}, observed = false, lastEvent = "none", pending = {}, announced = {}, sourceNumber = 0, lastSignature = nil, lastReason = "not scanned" }
IWL.LootBridge = Bridge

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok then return a, b, c, d, e, f end
    return nil
end

function Bridge:Scan(event)
    self.lastEvent = event or "manual"
    local count = safe(GetNumLootItems)
    if type(count) ~= "number" then
        self.observed = false
        return false
    end
    self.observed = true
    local entries = {}
    for slot = 1, math.min(count, 80) do
        local link = safe(GetLootSlotLink, slot)
        if type(link) == "string" and link:find("|Hitem:", 1, true) then
            local quality = IWL:ItemQuality(link)
            -- WoW loot slot quality is available even when GetItemInfo is uncached.
            if type(GetLootSlotInfo) == "function" then
                local _, _, _, slotQuality4, slotQuality5 = safe(GetLootSlotInfo, slot)
                -- Different client builds expose quality at different return positions.
                if type(slotQuality5) == "number" and slotQuality5 >= 0 and slotQuality5 <= 7 then
                    quality = slotQuality5
                elseif type(slotQuality4) == "number" and slotQuality4 >= 0 and slotQuality4 <= 7 then
                    quality = slotQuality4
                end
            end
            if type(quality) ~= "number" then
                local hex = link:match("|c[fF][fF](%x%x%x%x%x%x)")
                local known = { ["9d9d9d"]=0, ["ffffff"]=1, ["1eff00"]=2, ["0070dd"]=3, ["a335ee"]=4, ["ff8000"]=5 }
                if hex then quality = known[hex:lower()] end
            end
            entries[#entries + 1] = { slot = slot, link = link, quality = quality }
        end
    end
    self.drops = entries
    return true
end

function Bridge:List()
    local method, master, err = IWL:ForeverLootMethodDiagnostics()
    IWL:Print(("Loot bridge: Master Looter=%s, method=%s, API master=%s, error=%s"):format(
        tostring(IWL:MasterLootActive()), tostring(method), tostring(master), tostring(err)))
    if not self.observed then
        IWL:Print("Loot-slot API not available or no loot window scanned. You can still shift-click an item with /iwl start.")
        return
    end
    IWL:Print(("Automatic loot threshold: %s | addon threshold: %s | queued: %d | last result: %s"):format(
        tostring(self:AutoMinimumQuality()), tostring(IWL:MinimumQuality()), #self.pending, tostring(self.lastReason)))
    if #self.drops == 0 then IWL:Print("No linked equipment items detected in the latest loot window.") end
    for i, entry in ipairs(self.drops) do
        IWL:Print(("%d. slot %d: %s (quality %s)"):format(i, entry.slot, entry.link, tostring(entry.quality or "uncached")))
    end
end

-- Use the native loot threshold for automatic drops, when exposed by the client.
-- The addon-specific threshold remains the fallback for clients without this API.
function Bridge:AutoMinimumQuality()
    if type(GetLootThreshold) == "function" then
        local ok, quality = pcall(GetLootThreshold)
        if ok and type(quality) == "number" and quality >= 0 and quality <= 7 then
            return quality
        end
    end
    return IWL:MinimumQuality()
end

function Bridge:Start(index)
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then
        IWL:Print("Officer permission required.") return
    end
    local entry = self.drops[tonumber(index) or 0]
    if not entry then IWL:Print("No such observed drop. Open the loot window, then /iwl drops.") return end
    -- Roll:Start still validates officer status, Master Looter, rarity and active sessions.
    IWL.Roll:Start(entry.link, "Primary", entry.quality)
end

-- Auto-prepare one council session per eligible drop; never auto-award loot.
function Bridge:PrepareNext()
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then
        self.lastReason = "officer permission not available"; return
    end
    if not IWL:MasterLootActive() then self.lastReason = "Master Looter not active"; return end
    if IWL.Roll:Get() then self.lastReason = "existing roll session"; return end
    while #self.pending > 0 do
        local entry = table.remove(self.pending, 1)
        if entry and type(entry.quality) == "number" and entry.quality >= self:AutoMinimumQuality() then
            local started = IWL.Roll:Start(entry.link, "Primary", entry.quality, self:AutoMinimumQuality())
            if started then
                local session = IWL.Roll:Get()
                if session then session.queueKey = entry.queueKey end
                self.lastReason = "session opened for " .. tostring(entry.link)
                return
            end
            self.lastReason = "Roll:Start rejected detected item"
        end
    end
end

function Bridge:OnLootEvent(event)
    if event == "LOOT_CLOSED" then
        self.lastEvent = event
        self.lastSignature = nil
        self.announced = {}
        self.drops = {}
        -- Keep already detected items for council review even after the loot window closes.
        self.sourceNumber = (self.sourceNumber or 0) + 1
        return
    end
    if event ~= "LOOT_OPENED" and event ~= "LOOT_READY" and event ~= "LOOT_SLOT_CHANGED" then return end
    if not self:Scan(event) then return end
    if not IWL:MasterLootActive() then return end
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then return end
    local signatures = {}
    for _, entry in ipairs(self.drops) do
        signatures[#signatures + 1] = tostring(entry.slot) .. ":" .. entry.link
    end
    local signature = table.concat(signatures, "|")
    if signature == self.lastSignature then return end
    self.lastSignature = signature
    for _, entry in ipairs(self.drops) do
        local key = tostring(entry.slot) .. ":" .. entry.link
        if not self.announced[key] then
            self.announced[key] = true
            if type(entry.quality) == "number" and entry.quality >= self:AutoMinimumQuality() then
                entry.queueKey = tostring(self.sourceNumber or 0) .. ":" .. key
                table.insert(self.pending, entry)
            else
                self.lastReason = ("drop quality %s below automatic threshold %s"):format(tostring(entry.quality), tostring(self:AutoMinimumQuality()))
            end
        end
    end
    self:PrepareNext()
end

function Bridge:QueueCount()
    return #self.pending + (IWL.Roll:Get() and 1 or 0)
end
function Bridge:QueueList()
    local result = {}
    local session = IWL.Roll:Get()
    if session then result[#result+1] = {link=session.itemLink, state=session.status, active=true} end
    for _, item in ipairs(self.pending) do
        result[#result+1] = {link=item.link, state="Queued", active=false}
    end
    return result
end
