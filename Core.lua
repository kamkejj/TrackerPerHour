-- Game events, saved variables and slash commands. addons/tests/test_trackerperhour.py drives this through a stub.
local ADDON, ns = ...
local Session, Format = ns.Session, ns.Format

-- The name players see. ADDON, the folder name, stays the name the game and the minimap library know it by.
ns.TITLE = "Tracker Per Hour"

local DEFAULT_SETTINGS = {
  showMinimap = true, locked = false,
  showGoldNet = true, showGoldGross = true, showKills = true, showXP = true,
  showRepAV = true, showRankPoints = true,
  countPet = true, autoStart = false,
  style = "minimal",
}

-- The client's own coin icons, sized to the text they sit in.
local COIN_ICONS = {
  "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
  "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
  "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}

-- Battleground reputations, one row each. key names the faction in the session, setting switches
-- the row on, and Alliance and Horde are the faction IDs for each side.
local BG_REPS = {
  { key = "av", label = "AV rep", setting = "showRepAV", Alliance = 730, Horde = 729 }, -- Stormpike Guard, Frostwolf Clan
}

-- The faction's total reputation, or nil if the client does not say. Like other Forever addons, this
-- reads C_Reputation first and falls back to the older function.
local function standing(factionID)
  local value
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local data = C_Reputation.GetFactionDataByID(factionID)
    value = data and data.currentStanding
  elseif GetFactionInfoByID then
    value = select(6, GetFactionInfoByID(factionID))
  end
  -- Comparing a secret value raises an error, so it is checked before anything else.
  if issecretvalue(value) then return nil end
  return value
end

-- The standing of every tracked faction for the player's side, by key. Empty for a character on neither side.
local function repStandings()
  local side, standings = UnitFactionGroup("player"), {}
  for _, rep in ipairs(BG_REPS) do
    local factionID = rep[side]
    if factionID then standings[rep.key] = standing(factionID) end
  end
  return standings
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

-- The windows add functions here to redraw when the session or a setting changes.
ns.listeners = {}
function ns.changed()
  for _, listener in ipairs(ns.listeners) do listener() end
end

function ns.start()
  Session.start(ns.db.session, GetTime(), GetMoney(), UnitXP("player"), UnitXPMax("player"), repStandings(), pvpRank())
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
  local reps = {}
  for _, rep in ipairs(BG_REPS) do
    if settings[rep.setting] then reps[#reps + 1] = { rep.key, rep.label } end
  end
  return Format.lines(ns.db.session, GetTime(), {
    goldNet = settings.showGoldNet, goldGross = settings.showGoldGross,
    kills = settings.showKills, xp = settings.showXP,
    xpNow = UnitXP("player"), xpMax = UnitXPMax("player"), level = UnitLevel("player"),
    xpOff = cannotGainXP(), coinUnits = COIN_ICONS, reps = reps,
    rankPoints = settings.showRankPoints, rank = settings.showRankPoints and pvpRank() or nil, topRank = TOP_RANK,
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

function events.PLAYER_XP_UPDATE()
  Session.xp(ns.db.session, UnitXP("player"), UnitXPMax("player"), GetTime())
end

function events.UPDATE_FACTION()
  for key, value in pairs(repStandings()) do Session.rep(ns.db.session, key, value, GetTime()) end
  Session.rank(ns.db.session, pvpRank(), GetTime())
end

function events.PARTY_KILL(attackerGUID)
  local mine = sameGUID(attackerGUID, UnitGUID("player"))
    or (ns.db.settings.countPet and sameGUID(attackerGUID, UnitGUID("pet")))
  if mine then Session.kill(ns.db.session) end
end

local frame = CreateFrame("Frame")
for event in pairs(events) do frame:RegisterEvent(event) end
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
