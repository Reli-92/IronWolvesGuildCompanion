local _, IWL = ...
local Board = {}
IWL.Bounties = Board

local PREFIX = "IWGC_BOUNTY"
local RETENTION = 30 * 86400
local LIFETIME = 7 * 86400

local function text(value, limit)
    if type(value) ~= "string" then return end
    value = value:match("^%s*(.-)%s*$")
    if #value <= limit and not value:find("[%c|]") then return value end
end

local FACTIONS = {Alliance = "A", Horde = "H"}
local sightings = {}

local function readable(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function faction(unit)
    return FACTIONS[readable(UnitFactionGroup(unit))]
end

local function validGuid(guid)
    return type(guid) == "string" and #guid <= 32 and guid:match("^Player%-%d+%-%x+$")
end

function Board:Observe(unit)
    if not readable(UnitIsPlayer(unit)) then return end
    local side = faction(unit)
    local guid = readable(UnitGUID(unit))
    local name = text(readable(GetUnitName(unit, true)), 32)
    if not side or not validGuid(guid) or not name or name == "" then return end
    if #sightings >= 200 then table.remove(sightings, 1) end
    for i = #sightings, 1, -1 do
        if sightings[i].guid == guid then table.remove(sightings, i); break end
    end
    local sighting = {guid = guid, name = name, side = side}
    sightings[#sightings + 1] = sighting
    return sighting
end

function Board:ValidateTarget(name)
    local ownFaction = faction("player")
    if not ownFaction then return nil, "Your character's faction is unavailable." end
    local names = IWL.GuildInterface.Names
    local key = names.Key(text(name, 32))
    if key == "" then return nil, "Enter a player name or choose Use target." end
    local current = self:Observe("target")
    local match
    if current and names.Key(current.name) == key then
        match = current
    else
        for _, sighting in ipairs(sightings) do
            local candidate = names.Key(sighting.name)
            if candidate == key or candidate:match("^%S+") == key then
                if match then return nil, "Several players match. Target the player and choose Use target." end
                match = sighting
            end
        end
    end
    if not match then return nil, "Target or mouse over that player first." end
    if match.side == ownFaction then return nil, "Choose a player from the opposing faction." end
    return match
end

local function guildName(name)
    local names = IWL.GuildInterface.Names
    local key = names.Key(name)
    if key == "" then return end
    local alias, count = nil, 0
    for _, member in ipairs(IWL.GuildRoster.members) do
        local candidate = names.Key(member.name)
        if candidate == key then return candidate end
        if key == candidate:match("^%S+") then alias, count = candidate, count + 1 end
    end
    if count == 1 then return alias end
end

local function player()
    local ns = IWL.GuildInterface
    return guildName(ns.PlayerName())
end

local function idValid(id)
    return type(id) == "string" and #id <= 60 and id:match("^%d+%-%d+%-.+$") and text(id, 60) == id
end

function Board:Data()
    local db = IronWolvesGuildDB
    db.bounties = db.bounties or {records = {}, claims = {}, serial = 0}
    return db.bounties
end

function Board:IsOfficer()
    return IWL:IsIronWolvesMember() and IWL.Permissions:Can("officer_dashboard")
end

function Board:CanResolve(record)
    return record and IWL:IsIronWolvesMember() and record.owner == player() and self:Status(record) == "Open"
end

function Board:Deadline(record)
    return record.created + LIFETIME
end

function Board:Status(record)
    if record.state ~= "Open" then return record.state end
    if not record.guid then return "Unverified" end
    if time() >= self:Deadline(record) then return "Expired" end
    return "Open"
end

function Board:Init()
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then pcall(register, PREFIX) end
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("PLAYER_TARGET_CHANGED")
    watch:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    watch:SetScript("OnEvent", function(_, event)
        if IWL:IsIronWolvesMember() then
            Board:Observe(event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover")
        end
    end)
end

local function changed()
    IWL.GuildInterface.Fire("BOUNTIES")
end

local function send(message, target)
    return IWL.Transport:Send(PREFIX, message, target and "WHISPER" or "GUILD", target)
end

local function sendRecord(record, target)
    return send(table.concat({"V", record.id, record.created, record.state,
        record.target, record.zone, record.reward, record.winner or "", record.guid, record.side, "end"}, "|"), target)
end

function Board:Request()
    if not IWL:IsIronWolvesMember() then return end
    local now = time()
    if not self.lastRequest or now - self.lastRequest >= 60 then
        if send("REQ") then self.lastRequest = now end
    end
    local db = self:Data()
    local expired = {}
    for id, record in pairs(db.records) do
        if now - record.created > RETENTION then expired[#expired + 1] = id end
    end
    for _, id in ipairs(expired) do db.records[id], db.claims[id] = nil, nil end
end

function Board:Post(target, zone, reward)
    if not IWL:IsIronWolvesMember() then return nil, "Guild membership required." end
    local owner = player()
    if not owner then IWL.GuildRoster:Request(); return nil, "Waiting for the guild roster." end
    local sighting, error = self:ValidateTarget(target)
    if not sighting then return nil, error end
    zone, reward = text(zone, 24), text(reward, 24)
    if not zone or not reward or reward == "" then return nil, "Enter a reward. Zone and reward allow up to 24 bytes each." end
    local db = self:Data()
    local created = time()
    db.serial = db.serial + 1
    local id = ("%d-%d-%s"):format(created, db.serial, owner)
    if not idValid(id) then return nil, "Your character name is too long to post a bounty." end
    local record = {id = id, created = created, owner = owner, state = "Open", target = sighting.name,
        zone = zone, reward = reward, guid = sighting.guid, side = sighting.side}
    if not sendRecord(record) then return nil, "Could not queue the bounty. Try again." end
    db.records[id] = record
    changed()
    return id
end

function Board:Claim(id, note)
    if not IWL:IsIronWolvesMember() then return nil, "Guild membership required." end
    local db = self:Data()
    local record = db.records[id]
    local claimant = player()
    if not record or self:Status(record) ~= "Open" then return nil, "This bounty is closed." end
    if not claimant then return nil, "Waiting for the guild roster." end
    if claimant == record.owner then return nil, "You posted this bounty." end
    note = text(note, 110)
    if not note or note == "" then return nil, "Enter a short note describing the PvP kill." end
    local now = time()
    local claims = db.claims[id] or {}
    local at = math.max(now, claims[claimant] and claims[claimant].at + 1 or now)
    if not send(table.concat({"C", id, at, note, "end"}, "|")) then
        return nil, "Could not queue the claim. Try again."
    end
    claims[claimant] = {at = at, note = note}
    db.claims[id] = claims
    changed()
    return true
end

function Board:Resolve(id, winner)
    local db = self:Data()
    local record = db.records[id]
    if not self:CanResolve(record) then return nil, "Only the poster can close an open bounty." end
    if winner and not (db.claims[id] and db.claims[id][winner]) then return nil, "Select a submitted claim." end
    local update = {}
    for key, value in pairs(record) do update[key] = value end
    update.state = winner and "Awarded" or "Cancelled"
    update.winner = winner
    if not sendRecord(update) then return nil, "Could not queue the update. Try again." end
    db.records[id] = update
    changed()
    return true
end

function Board:OnMessage(prefix, message, channel, sender)
    if prefix ~= PREFIX or not IWL:IsIronWolvesMember() or type(message) ~= "string" or #message > 255
        or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if not IWL.GuildRoster.ready then IWL.GuildRoster:Refresh() end
    local author, me = guildName(sender), player()
    if not author or author == me then return end
    local db = self:Data()
    local now = time()
    if message == "REQ" then
        if channel ~= "GUILD" then return end
        self.requests = self.requests or {}
        if self.requests[author] and now - self.requests[author] < 60 then return end
        self.requests[author] = now
        local officer = self:IsOfficer()
        for id, record in pairs(db.records) do
            if record.guid and (record.owner == me or officer) and now - record.created <= RETENTION then
                sendRecord(record, sender)
            end
            local mine = db.claims[id] and db.claims[id][me]
            if mine and record.owner == author and self:Status(record) == "Open" then
                send(table.concat({"C", id, mine.at, mine.note, "end"}, "|"), sender)
            end
        end
        return
    end
    local kind, id, timestamp, a, b, c, d, e, guid, side, ending = strsplit("|", message)
    local at = tonumber(timestamp)
    if not idValid(id) or not at or at <= 0 or at % 1 ~= 0 or at > now + 300 or now - at > RETENTION then return end
    local current = db.records[id]
    if kind == "V" then
        local owner = id:match("^%d+%-%d+%-(.+)$")
        if author ~= owner and (channel ~= "WHISPER" or not IWL:IsGuildOfficer(sender)) then return end
        local ownFaction = faction("player")
        if ending ~= "end" or not validGuid(guid) or not ownFaction or (side ~= "A" and side ~= "H")
            or side == ownFaction then return end
        local state, target, zone, reward, winner = a, text(b, 32), text(c, 24), text(d, 24), text(e, 44)
        if not target or target == "" or not zone or not reward or reward == ""
            or not winner or (state ~= "Open" and state ~= "Awarded" and state ~= "Cancelled")
            or (state == "Awarded") ~= (winner ~= "") or winner == owner
            then return end
        if current and (current.state ~= "Open" or state == "Open" or current.owner ~= owner
            or current.guid ~= guid or current.side ~= side or current.target ~= target or current.zone ~= zone or current.reward ~= reward or current.created ~= at) then return end
        db.records[id] = {id = id, created = at, owner = owner, state = state, target = target, zone = zone,
            reward = reward, winner = winner ~= "" and winner or nil, guid = guid, side = side}
    elseif kind == "C" then
        local note = text(a, 110)
        if not current or self:Status(current) ~= "Open" or author == current.owner
            or b ~= "end" or not note or note == "" then return end
        local claims = db.claims[id] or {}
        if claims[author] and claims[author].at >= at then return end
        claims[author] = {at = at, note = note}
        db.claims[id] = claims
    else
        return
    end
    changed()
end
