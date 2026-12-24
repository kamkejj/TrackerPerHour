-- Session state and maths. Calls no WoW API, so addons/tests/test_trackerperhour.py runs it under luajit.
-- Turning a session into text is Format.lua's job.
-- A session is a plain table so it can be the saved variable itself.
local _, ns = ...
local Session = {}
ns.Session = Session

local RATE_GATE_SECONDS = 30
local ROLLING_SECONDS = 3600
Session.RANK_KEY = "rank"

function Session.reset(s)
  -- firstStartedAt: when Start was first pressed, which a stop does not move. The rolling rates use it.
  s.running, s.startedAt, s.firstStartedAt, s.banked = false, nil, nil, 0
  s.gained, s.spent, s.kills, s.xp = 0, 0, 0, 0
  -- Each coin or XP change as { at = GetTime() seconds, change = amount }, oldest first, for the rolling rates.
  s.recentMoney, s.recentXP = {}, {}
  s.lastMoney, s.lastXP, s.lastXPMax = nil, nil, nil
  -- Reputation is kept per faction key (such as "av"): rep[key] is the session total, recentRep[key]
  -- its rolling list and lastRep[key] the standing last seen.
  s.rep, s.recentRep, s.lastRep = {}, {}, {}
  -- The PvP rank last seen, as Session.rank takes it. Its rank points are kept as reputation under RANK_KEY.
  s.lastRank = nil
  -- The hunter pet's XP: the session total, its rolling list, and the pet last seen, as Session.pet takes it.
  s.petXP, s.recentPetXP, s.lastPet = 0, {}, nil
  return s
end

function Session.new()
  return Session.reset({})
end

-- reps: the current standing of each tracked faction, by key; a faction left out is picked up on its first change.
-- rank: the PvP rank, as Session.rank takes it, or nil to pick it up on its first change.
-- pet: the active pet, as Session.pet takes it, or nil if there is none.
function Session.start(s, now, money, xp, xpMax, reps, rank, pet)
  if s.running then return end
  s.running, s.startedAt = true, now
  s.firstStartedAt = s.firstStartedAt or now
  s.lastMoney, s.lastXP, s.lastXPMax = money, xp, xpMax
  s.lastRep = {}
  for key, standing in pairs(reps or {}) do s.lastRep[key] = standing end
  s.lastRank = rank
  s.lastPet = pet
end

function Session.stop(s, now)
  if not s.running then return end
  s.banked = Session.seconds(s, now)
  s.running, s.startedAt = false, nil
end

function Session.seconds(s, now)
  return s.banked + (s.running and now - s.startedAt or 0)
end

function Session.perHour(s, total, now)
  local seconds = Session.seconds(s, now)
  if seconds < RATE_GATE_SECONDS then return nil end
  return total * 3600 / seconds
end

-- Amount per hour over the last hour of real time, so an hour with nothing reads zero, and time
-- spent stopped counts as an hour with nothing. Before Start was first pressed an hour ago, the rate
-- is taken over the time since then. recent: s.recentMoney or s.recentXP.
function Session.rollingPerHour(s, recent, now)
  -- Sessions saved before firstStartedAt existed fall back to the current run's start.
  local first = s.firstStartedAt or s.startedAt
  if not first or now - first < RATE_GATE_SECONDS then return nil end
  local total = 0
  for _, entry in ipairs(recent or {}) do
    if entry.at > now - ROLLING_SECONDS then total = total + entry.change end
  end
  -- Spending more coin than came in reads zero, not a negative rate.
  return math.max(0, total * 3600 / math.min(now - first, ROLLING_SECONDS))
end

-- Adds a change to the list t[key] and drops the ones more than an hour old.
local function remember(t, key, change, now)
  -- Sessions saved before a rolling rate existed have no list for it.
  local recent = t[key] or {}
  t[key] = recent
  recent[#recent + 1] = { at = now, change = change }
  while recent[1].at <= now - ROLLING_SECONDS do table.remove(recent, 1) end
end

function Session.money(s, money, now)
  if not s.running then return end
  local change = money - s.lastMoney
  if change > 0 then s.gained = s.gained + change else s.spent = s.spent - change end
  s.lastMoney = money
  remember(s, "recentMoney", change, now)
end

function Session.kill(s)
  if s.running then s.kills = s.kills + 1 end
end

function Session.xp(s, xp, xpMax, now)
  if not s.running then return end
  -- The bar's size changes on a level-up, and XP is never lost, so a smaller value means the same.
  local levelled = xpMax ~= s.lastXPMax or xp < s.lastXP
  local change = levelled and (s.lastXPMax - s.lastXP) + xp or xp - s.lastXP
  s.xp = s.xp + change
  s.lastXP, s.lastXPMax = xp, xpMax
  if change > 0 then remember(s, "recentXP", change, now) end
end

-- Sessions saved before reputation was tracked have none of these tables.
local function repTables(s)
  s.rep, s.recentRep, s.lastRep = s.rep or {}, s.recentRep or {}, s.lastRep or {}
end

local function addRep(s, key, change, now)
  s.rep[key] = (s.rep[key] or 0) + change
  remember(s.recentRep, key, change, now)
end

-- standing: the faction's total reputation, which keeps counting up across Friendly, Honored and so on.
-- Losses count against gains, as spent coin does.
function Session.rep(s, key, standing, now)
  if not s.running or standing == nil then return end
  repTables(s)
  local last = s.lastRep[key]
  s.lastRep[key] = standing
  if last == nil or standing == last then return end
  addRep(s, key, standing - last, now)
end

-- rank: { level, earned, threshold }. earned is the rank points toward the next rank and counts up from
-- 0 to threshold, when level goes up and earned starts again, as the XP bar does on a level-up.
function Session.rank(s, rank, now)
  if not s.running or rank == nil then return end
  repTables(s)
  local last = s.lastRank
  s.lastRank = rank
  if last == nil then return end
  local change
  if rank.level == last.level then
    change = rank.earned - last.earned
  elseif rank.level == last.level + 1 then
    change = last.threshold - last.earned + rank.earned
  end
  -- A rank gained or lost by more than one step cannot be measured, so it is left out.
  if change and change ~= 0 then addRep(s, Session.RANK_KEY, change, now) end
end

-- pet: { id, level, xp, xpMax } for the active pet, or nil when there is none. id tells one pet from
-- another and may be nil when the client does not say. xp counts up from 0 to xpMax, then level goes
-- up and xp starts again, as the player's XP bar does.
-- Swapping pets starts counting afresh from the new pet, so its XP is not taken as XP gained.
function Session.pet(s, pet, now)
  if not s.running then return end
  -- Sessions saved before pet XP was tracked have none of these.
  s.petXP, s.recentPetXP = s.petXP or 0, s.recentPetXP or {}
  local last = s.lastPet
  s.lastPet = pet
  if last == nil or pet == nil then return end
  if last.id ~= nil and pet.id ~= nil and last.id ~= pet.id then return end
  local change
  if pet.level == last.level then
    change = pet.xp - last.xp
  elseif pet.level == last.level + 1 then
    change = last.xpMax - last.xp + pet.xp
  end
  -- Pets do not lose XP, so a drop means another pet the id could not tell apart; it is left out.
  if change and change > 0 then
    s.petXP = s.petXP + change
    remember(s, "recentPetXP", change, now)
  end
end
