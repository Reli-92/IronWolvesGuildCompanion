local _, IWL = ...
local Raid = {}
IWL.RaidTeams = Raid

function Raid:Data()
    local db = IronWolvesGuildDB
    db.management = db.management or {}
    local management = db.management
    management.raidTeams = management.raidTeams or {}
    management.attendance = management.attendance or {}
    return management.raidTeams, management.attendance
end

function Raid:CanEdit()
    return IWL:IsIronWolvesMember() and IWL.Permissions:Can("officer_dashboard")
end

local function label(text)
    return text:match("^%s*(.-)%s*$"):gsub("[%c|]", "")
end

function Raid:Create(text)
    if not self:CanEdit() then return nil, "Officer access required." end
    local name = label(text)
    if name == "" then return nil, "Enter a team name." end
    local teams = self:Data()
    local key = name:lower()
    if teams[key] then return nil, "A team with that name already exists." end
    teams[key] = { name = name, members = {}, edits = {} }
    self:Send("team", {name = name, edits = {}})
    return key
end

local function rosterName(input)
    local names = IWL.GuildInterface.Names
    local wanted = names.Key(input)
    if wanted == "" then return end
    local alias, matches = nil, 0
    for _, member in ipairs(IWL.GuildRoster.members) do
        if names.Key(member.name) == wanted then return member.name end
        if names.Key(names.Normalize(member.name):match("^%S+")) == wanted then
            alias, matches = member.name, matches + 1
        end
    end
    if matches == 1 then return alias end
end

function Raid:SetMember(key, input, include)
    if not self:CanEdit() then return nil, "Officer access required." end
    local team = self:Data()[key]
    if not team then return nil, "Select a raid team." end
    local name = input
    if include then
        name = rosterName(label(input))
        if not name then
            IWL.GuildRoster:Request()
            return nil, "Enter a character name from the guild roster."
        end
    elseif not team.members[name] then
        return nil, "This character is no longer on the team."
    end
    local edit = {self:Stamp(), IWL:Me(), include}
    team.edits[name] = edit
    team.members[name] = include and true or nil
    self:Send("team", {name = team.name, edits = {[name] = edit}})
    return true
end

function Raid:Record(key, text)
    if not self:CanEdit() then return nil, "Officer access required." end
    local teams, attendance = self:Data()
    local team = teams[key]
    if not team then return nil, "Select a raid team." end
    if not IsInRaid() then return nil, "Join a raid before recording attendance." end
    if not next(team.members) then return nil, "Add members to this team first." end
    local present, readable = {}, false
    for _, unit in ipairs(IWL:GetGroupUnits()) do
        local fullName = IWL.GuildInterface.Names.FromUnit(UnitName(unit))
        if fullName ~= "" then readable = true end
        local name = rosterName(fullName)
        if name then present[name] = true end
    end
    if not readable then return nil, "The current raid roster is unavailable." end
    local names, absent = {}, {}
    for name in pairs(team.members) do
        local list = present[name] and names or absent
        list[#list + 1] = name
    end
    table.sort(names)
    table.sort(absent)
    local raid = label(text)
    if raid == "" then
        local instance, kind
        if GetInstanceInfo then instance, kind = GetInstanceInfo() end
        raid = kind == "raid" and instance or "Raid"
    end
    local author = IWL:Me()
    local at = time()
    local record = {
        id = author .. "-" .. self:Stamp(), at = at, label = raid, team = key,
        names = names, absent = absent, recordedBy = author,
    }
    table.insert(attendance, 1, record)
    self:Send("attendance", record)
    return true
end

-- Send one team update or attendance record at a time using GuildInterface's
-- existing envelope and fragment format. Officers may relay saved records.
local PREFIX = "IWGC_RAID"
local assembler, requests, traffic
local sequence = 0

function Raid:Init()
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then register(PREFIX) end
end

function Raid:Send(kind, record, target)
    local protocol = IWL.GuildInterface.Protocol
    sequence = sequence + 1
    local parts = protocol.Chunk(("%x%06x"):format(time(), sequence), protocol.Encode(kind, record))
    if #parts > protocol.MAX_PARTS then return end
    for _, part in ipairs(parts) do
        IWL.Transport:Send(PREFIX, part, target and "WHISPER" or "GUILD", target)
    end
end

function Raid:Request()
    local now = time()
    if self.lastRequest and now - self.lastRequest < 120 then return end
    self.lastRequest = now
    IWL.Transport:Send(PREFIX, "REQ", "GUILD")
end

function Raid:Stamp()
    local teams = self:Data()
    local revision = time()
    for _, team in pairs(teams) do
        for _, edit in pairs(team.edits or {}) do revision = math.max(revision, edit[1]) end
    end
    local management = IronWolvesGuildDB.management
    revision = math.max(revision, management.raidRevision or 0) + 1
    management.raidRevision = revision
    return revision
end

local function validText(text, limit)
    return type(text) == "string" and #text > 0 and #text <= limit and text == label(text)
end

local function newer(incoming, existing)
    return not existing or incoming[1] > existing[1]
        or (incoming[1] == existing[1] and incoming[2] > existing[2])
end

function Raid:MergeTeam(record)
    if not validText(record.name, 128) or type(record.edits) ~= "table" then return end
    local teams = self:Data()
    local key = record.name:lower()
    local team = teams[key] or {name = record.name, members = {}, edits = {}}
    if record.name < team.name then team.name = record.name end
    team.edits = team.edits or {}
    for member, edit in pairs(record.edits) do
        if validText(member, 128) and type(edit) == "table" and type(edit[1]) == "number"
            and edit[1] > 0 and edit[1] <= time() + 86400 and validText(edit[2], 128)
            and type(edit[3]) == "boolean" and newer(edit, team.edits[member]) then
            team.edits[member] = edit
            team.members[member] = edit[3] and true or nil
        end
    end
    teams[key] = team
end

function Raid:MergeAttendance(record)
    if not validText(record.id, 160) or not validText(record.team, 128)
        or not validText(record.label, 192) or not validText(record.recordedBy, 128)
        or type(record.at) ~= "number" or record.at < 0 or record.at > time() + 300
        or type(record.names) ~= "table" or type(record.absent) ~= "table" then return end
    for _, list in ipairs({record.names, record.absent}) do
        for index, name in pairs(list) do
            if type(index) ~= "number" or index < 1 or index > #list or index % 1 ~= 0
                or not validText(name, 128) then return end
        end
    end
    local _, attendance = self:Data()
    for _, entry in ipairs(attendance) do
        if entry.id == record.id then return end
    end
    attendance[#attendance + 1] = record
    table.sort(attendance, function(a, b) return a.at > b.at end)
end

function Raid:OnMessage(prefix, message, channel, sender)
    if prefix ~= PREFIX or not IWL:IsIronWolvesMember() or not sender or IWL:Norm(sender) == IWL:Me()
        or (channel ~= "GUILD" and channel ~= "WHISPER") or not IWL:IsGuildMemberName(sender) then return end
    local protocol = IWL.GuildInterface.Protocol
    local now = time()
    if message == "REQ" then
        if channel ~= "GUILD" or not self:CanEdit() then return end
        requests = requests or protocol.NewLimiter(1, 120)
        if not protocol.Allow(requests, sender, now) then return end
        local teams, attendance = self:Data()
        for _, team in pairs(teams) do self:Send("team", {name = team.name, edits = team.edits or {}}, sender) end
        local count = 0
        for _, record in ipairs(attendance) do
            if record.id then
                self:Send("attendance", record, sender)
                count = count + 1
                if count >= 30 then break end
            end
        end
        return
    end
    if not IWL:IsGuildOfficer(sender) then return end
    assembler = assembler or protocol.NewAssembler()
    traffic = traffic or protocol.NewLimiter(400, 60)
    if not protocol.IsPart(message) or not protocol.Allow(traffic, sender, now) then return end
    local payload = protocol.AddPart(assembler, sender, message, now)
    if not payload then return end
    local envelope = protocol.Decode(payload)
    if not envelope then return end
    if envelope.t == "team" then
        self:MergeTeam(envelope.d)
    elseif envelope.t == "attendance" then
        self:MergeAttendance(envelope.d)
    else
        return
    end
    if IWL.UI.RefreshCompanion then IWL.UI:RefreshCompanion() end
end
