-- Game events, saved variables and slash commands. addons/tests/test_trackerperhour.py drives this through a stub.
local ADDON, ns = ...
local Session, Format = ns.Session, ns.Format

-- The name players see. ADDON, the folder name, stays the name the game and the minimap library know it by.
ns.TITLE = "Tracker Per Hour"

local DEFAULT_SETTINGS = {
  showMinimap = true, locked = false,
  showGoldNet = true, showGoldGross = true, showKills = true, showXP = true,
  showRepAV = false, showRepWSG = false, showRepAB = false, showRepDI = false,
  showRankPoints = true,
  showPetXP = true,
  countPet = true, autoStart = false,
  style = "minimal",
}

-- The client's own coin icons, sized to the text they sit in.
local COIN_ICONS = {
  "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
  "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
  "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}

-- Battleground reputations, one row each. key names the faction in the session, name is the short
-- name the rows show (or a table of names by side, when each side uses its own), setting switches
-- the rows on, and Alliance and Horde are the faction IDs for each side.
local BG_REPS = {
  { key = "av", name = "AV", setting = "showRepAV", Alliance = 730, Horde = 729 }, -- Stormpike Guard, Frostwolf Clan
  { key = "wsg", name = "WSG", setting = "showRepWSG", Alliance = 890, Horde = 889 }, -- Silverwing Sentinels, Warsong Outriders
  { key = "ab", name = "AB", setting = "showRepAB", Alliance = 509, Horde = 510 }, -- League of Arathor, The Defilers
  -- New in Forever: Theramore Expeditionary Force, Darkspear Raiders
  { key = "di", name = { Alliance = "DI", Horde = "DR" }, setting = "showRepDI", Alliance = 2799, Horde = 2798 },
}

-- Reputation ranks run from 1 (Hated) to 8 (Exalted). The client's own labels are used when it has them.
local MAX_RANK = MAX_REPUTATION_REACTION or 8
local RANK_NAMES = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local function rankName(rank)
  return _G["FACTION_STANDING_LABEL" .. rank] or RANK_NAMES[rank]
end

-- The faction's total reputation, its rank, and the totals at which this rank and the next start,
-- or nil for any the client does not say. Like other Forever addons, this reads C_Reputation first
-- and falls back to the older function.
local function factionInfo(factionID)
  local value, rank, startAt, nextAt
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local data = C_Reputation.GetFactionDataByID(factionID)
    if data then
      value, rank = data.currentStanding, data.reaction
      startAt, nextAt = data.currentReactionThreshold, data.nextReactionThreshold
    end
  elseif GetFactionInfoByID then
    local _, _, standingID, barMin, barMax, barValue = GetFactionInfoByID(factionID)
    value, rank, startAt, nextAt = barValue, standingID, barMin, barMax
  end
  -- Comparing a secret value raises an error, so each is checked before anything else.
  if issecretvalue(value) then value = nil end
  if issecretvalue(rank) then rank = nil end
  if issecretvalue(startAt) then startAt = nil end
  if issecretvalue(nextAt) then nextAt = nil end
  return value, rank, startAt, nextAt
end

-- The standing of every tracked faction for the player's side, by key. Empty for a character on neither side.
local function repStandings()
  local side, standings = UnitFactionGroup("player"), {}
  for _, rep in ipairs(BG_REPS) do
    local factionID = rep[side]
    if factionID then standings[rep.key] = (factionInfo(factionID)) end
  end
  return standings
end

-- What the faction needs for its next rank, as { needed = reputation still to earn, rank = the next
-- rank's name, earned and size = progress through the current rank }, { maxed = true } at Exalted,
-- or nil if the client does not say. earned and size are nil if the client gives no start for the rank.
local function nextRank(factionID)
  local value, rank, startAt, nextAt = factionInfo(factionID)
  if not rank then return nil end
  if rank >= MAX_RANK then return { maxed = true, rank = rankName(MAX_RANK) } end
  if not value or not nextAt then return nil end
  local progress = { needed = math.max(0, nextAt - value), rank = rankName(rank + 1) }
  if startAt and nextAt > startAt then
    progress.earned, progress.size = math.max(0, value - startAt), nextAt - startAt
  end
  return progress
end

-- On Forever the PvP rank is a renown faction: the renown level is the rank (0 is Civilian), and the
-- renown reputation is the rank points earned toward the next rank. ForeverDungeonJournal and
-- EnhanceQoL read it the same way.
local RANK_FACTION, TOP_RANK = 2800, 14

-- The PvP rank as Session.rank takes it, or nil if the client does not say.
local function pvpRank()
  if not (C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo) then return nil end
  local info = C_MajorFactions.GetMajorFactionProgressionInfo(RANK_FACTION)
  if not info then return nil end
  local rank = { level = info.renownLevel, earned = info.renownReputationEarned, threshold = info.renownLevelThreshold }
  for _, field in ipairs({ "level", "earned", "threshold" }) do
    -- Comparing a secret value raises an error, so it is checked before anything else.
    local value = rank[field]
    if issecretvalue(value) or type(value) ~= "number" then return nil end
  end
  return rank
end

-- Only hunters have a pet that earns XP. The class token is the same in every language.
local function isHunter()
  return select(2, UnitClass("player")) == "HUNTER"
end

-- The active pet as Session.pet takes it, or nil if there is none or the client does not say.
local function activePet()
  if not (GetPetExperience and UnitExists("pet")) then return nil end
  local xp, xpMax = GetPetExperience()
  local pet = { level = UnitLevel("pet"), xp = xp, xpMax = xpMax }
  for _, field in ipairs({ "level", "xp", "xpMax" }) do
    -- Comparing a secret value raises an error, so it is checked before anything else.
    local value = pet[field]
    if issecretvalue(value) or type(value) ~= "number" then return nil end
  end
  -- The GUID tells one pet from another when the client gives it.
  local guid = UnitGUID("pet")
  if not issecretvalue(guid) then pet.id = guid end
  return pet
end

-- The windows add functions here to redraw when the session or a setting changes.
ns.listeners = {}
function ns.changed()
  for _, listener in ipairs(ns.listeners) do listener() end
end

function ns.start()
  Session.start(ns.db.session, GetTime(), GetMoney(), UnitXP("player"), UnitXPMax("player"), repStandings(), pvpRank(),
    activePet())
  ns.changed()
end

function ns.stop()
  Session.stop(ns.db.session, GetTime())
  ns.changed()
end

function ns.reset()
  Session.reset(ns.db.session)
  ns.changed()
end

-- Neither function is confirmed to exist on Forever, so a missing one means "can gain XP".
local function cannotGainXP()
  if IsXPUserDisabled and IsXPUserDisabled() then return true end
  local cap = GetMaxPlayerLevel and GetMaxPlayerLevel()
  return cap ~= nil and UnitLevel("player") >= cap
end

function ns.lines()
  local settings = ns.db.settings
  local side, reps = UnitFactionGroup("player"), {}
  local showPet = settings.showPetXP and isHunter()
  for _, rep in ipairs(BG_REPS) do
    if settings[rep.setting] then
      local factionID = rep[side]
      local name = type(rep.name) == "table" and (rep.name[side] or rep.name.Alliance) or rep.name
      reps[#reps + 1] = { rep.key, name, factionID and nextRank(factionID) }
    end
  end
  return Format.lines(ns.db.session, GetTime(), {
    goldNet = settings.showGoldNet, goldGross = settings.showGoldGross,
    kills = settings.showKills, xp = settings.showXP,
    xpNow = UnitXP("player"), xpMax = UnitXPMax("player"), level = UnitLevel("player"),
    xpOff = cannotGainXP(), coinUnits = COIN_ICONS, reps = reps,
    rankPoints = settings.showRankPoints, rank = settings.showRankPoints and pvpRank() or nil, topRank = TOP_RANK,
    petXP = showPet, pet = showPet and activePet() or nil,
  })
end

-- Comparing a secret value raises an error, so both sides are checked first.
local function sameGUID(a, b)
  return not issecretvalue(a) and not issecretvalue(b) and a ~= nil and a == b
end

local events = {}

function events.ADDON_LOADED(name)
  if name ~= ADDON then return end
  TrackerPerHourDB = TrackerPerHourDB or {}
  ns.db = TrackerPerHourDB
  ns.db.session = ns.db.session or Session.new()
  ns.db.window = ns.db.window or { shown = true }
  ns.db.settings = ns.db.settings or {}
  local settings = ns.db.settings
  -- Version 0.1.0 had one switch for both gold rows.
  if settings.showGold ~= nil then
    settings.showGoldNet, settings.showGoldGross, settings.showGold = settings.showGold, settings.showGold, nil
  end
  for key, value in pairs(DEFAULT_SETTINGS) do
    if settings[key] == nil then settings[key] = value end
  end
end

function events.PLAYER_ENTERING_WORLD(isInitialLogin)
  if isInitialLogin then
    Session.reset(ns.db.session)
    if ns.db.settings.autoStart then ns.start() end
  end
  ns.changed()
end

function events.PLAYER_MONEY()
  Session.money(ns.db.session, GetMoney(), GetTime())
end

-- Pet XP is counted by difference, so updating it on more events than it needs counts nothing twice.
local function petUpdate()
  Session.pet(ns.db.session, activePet(), GetTime())
end

function events.PLAYER_XP_UPDATE()
  Session.xp(ns.db.session, UnitXP("player"), UnitXPMax("player"), GetTime())
  -- A kill gives the pet XP too, so this keeps pet XP counted if the pet XP event is missing.
  petUpdate()
end

function events.UPDATE_FACTION()
  for key, value in pairs(repStandings()) do Session.rep(ns.db.session, key, value, GetTime()) end
  Session.rank(ns.db.session, pvpRank(), GetTime())
end

events.UNIT_PET_EXPERIENCE = petUpdate

-- A pet called, dismissed or swapped. Session.pet starts counting afresh from the new one.
function events.UNIT_PET(unit)
  if unit == "player" then petUpdate() end
end

function events.UNIT_LEVEL(unit)
  if unit == "pet" then petUpdate() end
end

function events.PARTY_KILL(attackerGUID)
  local mine = sameGUID(attackerGUID, UnitGUID("player"))
    or (ns.db.settings.countPet and sameGUID(attackerGUID, UnitGUID("pet")))
  if mine then Session.kill(ns.db.session) end
end

local frame = CreateFrame("Frame")
-- The pet XP event is not confirmed to exist on Forever, and registering an unknown event raises an
-- error, so it is only tried. Without it, pet XP is still counted when the player's XP changes.
local OPTIONAL_EVENTS = { UNIT_PET_EXPERIENCE = true }
for event in pairs(events) do
  if OPTIONAL_EVENTS[event] then pcall(frame.RegisterEvent, frame, event) else frame:RegisterEvent(event) end
end
frame:SetScript("OnEvent", function(_, event, ...) events[event](...) end)

local commands = {
  start = ns.start, stop = ns.stop, reset = ns.reset,
  open = function() ns.Window.open() end,
  config = function() ns.Config.toggle() end,
}

SLASH_TRACKERPERHOUR1 = "/tph"
SLASH_TRACKERPERHOUR2 = "/trackerperhour"
SlashCmdList.TRACKERPERHOUR = function(msg)
  local command = commands[msg:match("^%s*(.-)%s*$"):lower()]
  if command then command() else ns.Window.toggle() end
end
