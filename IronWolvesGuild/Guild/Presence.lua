local _, IWL = ...
local Presence = {seen = {}}
IWL.GuildPresence = Presence

-- Older Companion releases already use this prefix and message format.
local PREFIX = "IWGC5"
local MAX_AGE = 3900

function Presence:Init()
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then pcall(register, PREFIX) end
end

function Presence:Query(force)
    if not IWL:IsIronWolvesMember() then return end
    local now = time()
    if self.lastPing and now - self.lastPing < (force and 30 or 120) then return end
    if IWL.Transport:Send(PREFIX, "Q|" .. IWL.Version, "GUILD") then self.lastPing = now end
end

local function rosterKey(sender, names)
    local key = names.Key(sender)
    if key == "" then return end
    local first = key:match("^%S+")
    local alias, count = nil, 0
    for _, member in ipairs(IWL.GuildRoster.members) do
        local candidate = names.Key(member.name)
        if member.online and candidate == key then return candidate end
        if member.online and candidate:match("^%S+") == first then
            alias, count = candidate, count + 1
        end
    end
    -- Older clients may send a first name without its surname.
    if key == first and count == 1 then return alias end
end

function Presence:OnMessage(prefix, message, channel, sender)
    if prefix ~= PREFIX or channel ~= "GUILD" or type(message) ~= "string" or not IWL:IsIronWolvesMember() then return end
    if #message > 24 then return end
    local kind, version = message:match("^([QA])|(%d+%.%d+%.%d+)$")
    if not kind then return end
    local ns = IWL.GuildInterface
    if not IWL.GuildRoster.ready then IWL.GuildRoster:Refresh() end
    local key = rosterKey(sender, ns.Names)
    local own = ns.Names.Key(ns.Names.FromUnit(UnitName("player")))
    if not key or key == own then return end
    local now = time()
    local previous = self.seen[key]
    self.seen[key] = {at = now, version = version}
    local newer = ns.Protocol.NewerVersion(IWL.Version, self.latest, version)
    if newer and newer ~= self.latest then
        self.latest = newer
        IWL:Print("Guild Companion v" .. newer .. " detected in the guild. Installed version: v" .. IWL.Version .. ".")
    end
    if kind == "Q" and (not self.lastReply or now - self.lastReply >= 20) then
        self.lastReply = now
        local function reply() IWL.Transport:Send(PREFIX, "A|" .. IWL.Version, "GUILD") end
        if C_Timer and C_Timer.After then C_Timer.After(math.random(1, 4), reply) else reply() end
    end
    if not previous or previous.version ~= version or now - previous.at > MAX_AGE then
        ns.Fire("COMPANION_PRESENCE")
        if IWL.GuildUI and IWL.GuildUI.RefreshPresence then IWL.GuildUI:RefreshPresence() end
    end
end

function Presence:UserVersion(name, online)
    if not online or not IWL:IsIronWolvesMember() then return end
    local names = IWL.GuildInterface.Names
    local key = names.Key(name)
    if key == "" then return end
    local own = names.Key(names.FromUnit(UnitName("player")))
    if key == own or (own ~= "" and own:match("^%S+") == own and IWL:IsOwnRosterCharacter(name)) then
        return IWL.Version
    end
    local record = self.seen[key]
    if record and time() - record.at <= MAX_AGE then return record.version end
end

function Presence:Status(name, online)
    if not online then return "Offline" end
    local version = self:UserVersion(name, online)
    return version and "v" .. version or "Unknown"
end

function Presence:UpdateStatus()
    local installed = "Installed: v" .. IWL.Version
    if self.latest then return "Update available: v" .. self.latest .. "  |  " .. installed end
    return installed
end
