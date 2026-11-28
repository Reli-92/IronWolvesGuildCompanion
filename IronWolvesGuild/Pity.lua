local ADDON, IWL = ...
local C = IWL.Config

-- Pity is character-specific and item-specific, and persists across raids and tiers.

function IWL:GetPity(itemID, name)
    local t = self.db.pity[itemID]
    return (t and t[name]) or 0
end

-- Always clamps to 0..PITY_CAP. Every change is audited.
function IWL:RecordLootRoll(itemID, name)
    if not self:ValidItem(itemID) or not name then return end
    self.db.rolledItems = self.db.rolledItems or {}
    local items = self.db.rolledItems[name] or {}
    items[itemID] = true
    self.db.rolledItems[name] = items
end

function IWL:SetPity(itemID, name, value, reason, by)
    if not self:ValidItem(itemID) or not self:Norm(name) or type(value) ~= "number" or value ~= math.floor(value) then return nil, nil end
    name = self:Norm(name)
    value = math.max(0, math.min(C.PITY_CAP, value))
    if reason == "sync (roll)" or (reason and reason:match("^roll ")) then
        self:RecordLootRoll(itemID, name)
    end
    local old = self:GetPity(itemID, name)
    if value == old then return old, value end
    local t = self.db.pity[itemID] or {}
    t[name] = (value > 0) and value or nil
    self.db.pity[itemID] = next(t) and t or nil
    self:Audit("PITY", { item = itemID, char = name, old = old, new = value, reason = reason, source = by })
    self.UI:Refresh()
    return old, value
end

-- Officer correction of a single balance. A reason is required (audit log).
function IWL:AdminSetPity(itemID, name, value, reason)
    if not self:RequireOfficer() then return end
    if not reason or reason == "" then self:Print("A reason is required for administrative pity changes."); return end
    name = self:Norm(name)
    value = tonumber(value)
    if not self:ValidItem(itemID) or not name or not value or value ~= math.floor(value) or value < 0 or value > C.PITY_CAP then
        self:Print("Invalid item ID, character or pity amount (0-30 integer)."); return
    end
    local old, new = self:SetPity(itemID, name, value, "ADMIN: " .. reason)
    self:Print(("%s: pity on %s changed %d -> %d"):format(name, self:ItemDisplay(itemID), old, new))
    self.Comms:BroadcastPity(itemID, name, new, "admin")
end

-- Leadership-authorized transfer between two characters of the same player.
function IWL:TransferPity(from, to, itemID, reason)
    if not self:RequireLeader() then return end
    if not reason or reason == "" then self:Print("A reason is required for a pity transfer."); return end
    from, to = self:Norm(from), self:Norm(to)
    if not from or not to or from == to or not self:ValidItem(itemID) then self:Print("Invalid transfer characters or item ID."); return end
    local bal = self:GetPity(itemID, from)
    if bal <= 0 then self:Print(from .. " has no pity on that item."); return end
    if self:GetPity(itemID, to) > 0 then
        self:Print(to .. " already has pity on that item. A transfer may not stack or exceed +" .. C.PITY_CAP .. ".")
        return
    end
    self:SetPity(itemID, from, 0, ("TRANSFER to %s: %s"):format(to, reason))
    self:SetPity(itemID, to, bal, ("TRANSFER from %s: %s"):format(from, reason))
    self:Audit("TRANSFER", { item = itemID, char = from, to = to, balance = bal, approver = self:Me(), reason = reason })
    self.Comms:BroadcastPity(itemID, from, 0, "transfer")
    self.Comms:BroadcastPity(itemID, to, bal, "transfer")
    self:Print(("Transferred +%d on %s from %s to %s."):format(bal, self:ItemDisplay(itemID), from, to))
end

-- Leaving the guild permanently forfeits all pity (history stays in the audit log).
function IWL:ForfeitPity(name, reason)
    if not self:RequireOfficer() then return end
    name = self:Norm(name)
    if not name then self:Print("Specify a character to forfeit."); return end
    reason = (reason and reason ~= "") and reason or "left the guild"
    local count = 0
    for itemID, t in pairs(self.db.pity) do
        if t[name] then
            self:SetPity(itemID, name, 0, "FORFEIT: " .. reason)
            self.Comms:BroadcastPity(itemID, name, 0, "forfeit")
            count = count + 1
        end
    end
    self:Audit("FORFEIT", { char = name, items = count, reason = reason })
    self:Print(("Forfeited %d pity balance(s) for %s."):format(count, name))
end

-- Sorted list of {itemID, value} for one character.
function IWL:PityList(name)
    local list = {}
    for itemID, t in pairs(self.db.pity) do
        if t[name] then list[#list + 1] = { itemID = itemID, value = t[name] } end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.itemID < b.itemID
    end)
    return list
end
