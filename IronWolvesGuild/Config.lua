local ADDON, IWL = ...

local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
IWL.Version = getMetadata and getMetadata(ADDON, "Version") or "0.8.4"

-- Policy constants (from the Iron Wolves loot handbook).
-- Changing these changes guild policy: get leadership approval first.
IWL.Config = {
    PITY_STEP    = 5,     -- pity gained for each eligible, lost roll on a specific item
    PITY_CAP     = 30,    -- maximum pity bonus for any single item
    ROLL_WINDOW  = 300,   -- five-minute rolling window (seconds)
    EXTEND_STEP  = 300,   -- default officer extension (seconds)

    -- Handbook says a tie is settled by a reroll among the tied players only.
    -- true  = the reroll is natural /100 + pity again (same formula as the main roll)
    -- false = the reroll is the natural /100 only
    TIE_REROLL_USES_PITY = true,

    PREFIX = "IWLOOT",    -- addon message prefix

    -- Initial trusted guild leadership characters. Do not grant permissions based solely on a claimed rank.
    -- Leaders are also officers. Only leaders can publish the officer list,
    -- authorize guest pity, approve pity transfers, and change nothing else by default.
    LEADERS = { "Ammoreli", "Zandria" }, -- fallback leadership until guild-rank leadership mapping is confirmed

    -- Officers every client trusts even before a sync. Usually leave empty:
    -- leaders publish the live list in game with /iwl officers set Name1 Name2 ...
    DEFAULT_OFFICERS = {},
}
