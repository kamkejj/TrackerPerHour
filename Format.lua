-- Turns a session into the text the window and the minimap tooltip show. Calls no WoW API either.
local _, ns = ...
local Session = ns.Session
local Format = {}
ns.Format = Format

local COIN_LETTERS = { "g", "s", "c" }

-- units: what to write after the gold, silver and copper amounts. The game passes coin icons.
function Format.coin(copper, units)
  units = units or COIN_LETTERS
  local c = math.floor(math.abs(copper) + 0.5)
  local sign = (copper < 0 and c > 0) and "-" or ""
  local gold, silver = math.floor(c / 10000), math.floor(c / 100) % 100
  if gold > 0 then return string.format("%s%d%s %02d%s", sign, gold, units[1], silver, units[2]) end
  if silver > 0 then return string.format("%s%d%s %02d%s", sign, silver, units[2], c % 100, units[3]) end
  return string.format("%s%d%s", sign, c, units[3])
end

function Format.count(n)
  if n < 999.5 then return string.format("%d", math.floor(n + 0.5)) end
  if n < 999950 then return string.format("%.1fk", n / 1000) end
  return string.format("%.1fm", n / 1000000)
end

-- The whole number in full, with commas between thousands, such as 12,345.
function Format.exact(n)
  local text = string.format("%d", math.floor(n + 0.5))
  local grouped
  repeat
    text, grouped = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
  until grouped == 0
  return text
end

function Format.clock(seconds)
  local t = math.floor(seconds)
  return string.format("%d:%02d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60, t % 60)
end

function Format.duration(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 1 then return "<1m" end
  if minutes < 60 then return string.format("%dm", minutes) end
  return string.format("%dh %dm", math.floor(minutes / 60), minutes % 60)
end

local NO_VALUE = "--"

local function rateText(rate, format)
  return rate and format(rate) .. " /hr" or NO_VALUE, rate
end

local function perHourText(s, total, now, format)
  return rateText(Session.perHour(s, total, now), format)
end

-- view: { goldNet, goldGross, kills, xp = which rows to show; xpNow, xpMax = the XP bar;
--         level = the character's level; xpOff = character cannot gain XP; coinUnits = see Format.coin;
--         reps = a list of { key, name, nextRank } for the reputation rows to show, in order, where
--         nextRank is { needed, rank, earned, size } for the next rank, { maxed, rank } at the top one,
--         or nil if unknown;
--         rankPoints = show the rank points rows; rank = the PvP rank as Session.rank takes it, or nil
--         if the client does not say; topRank = the highest rank there is;
--         petXP = show the pet XP rows; pet = the active pet as Session.pet takes it, or nil if there is none }
-- Returns rows of { label, rate, total }, used by both the window and the minimap tooltip.
function Format.lines(s, now, view)
  local lines = {}
  local function coin(copper) return Format.coin(copper, view.coinUnits) end
  if view.goldNet then
    lines[#lines + 1] = { "Gold (rolling)", rateText(Session.rollingPerHour(s, s.recentMoney, now), coin),
      coin(s.gained - s.spent) .. " /net" }
  end
  if view.goldGross then
    -- All coin gained this session, not a rate, so the last column says so instead of repeating it.
    lines[#lines + 1] = { "Gold gross", coin(s.gained), "session" }
  end
  if view.kills then
    lines[#lines + 1] = { "Kills", perHourText(s, s.kills, now, Format.count), tostring(s.kills) }
  end
  if view.xp and view.xpOff then
    lines[#lines + 1] = { "XP (rolling)", NO_VALUE, NO_VALUE }
  elseif view.xp then
    -- The time to level runs on the rolling rate too, so it follows the current pace.
    local text, rate = rateText(Session.rollingPerHour(s, s.recentXP, now), Format.count)
    lines[#lines + 1] = { "XP (rolling)", text, Format.count(s.xp) }
    local needed = view.xpMax - view.xpNow
    local eta = rate and rate > 0 and Format.duration(needed / rate * 3600) or NO_VALUE
    lines[#lines + 1] = { "To level " .. (view.level + 1), Format.count(needed) .. " XP", eta }
  end
  for _, rep in ipairs(view.reps or {}) do
    local key, name, nextRank = rep[1], rep[2], rep[3]
    local recent, total = s.recentRep and s.recentRep[key], s.rep and s.rep[key] or 0
    local text, rate = rateText(Session.rollingPerHour(s, recent, now), Format.count)
    lines[#lines + 1] = { name .. " rep (rolling)", text, Format.count(total) }
    -- Like the time to level, the time to the next rank runs on the rolling rate.
    if nextRank and nextRank.maxed then
      lines[#lines + 1] = { name .. " rank", nextRank.rank, NO_VALUE }
    elseif nextRank then
      -- Progress through the current rank, such as 2,500/12,000, then what is left and how long it will take.
      local progress = nextRank.size and Format.exact(nextRank.earned) .. "/" .. Format.exact(nextRank.size)
        or NO_VALUE
      local left = Format.exact(nextRank.needed) .. " left"
      if rate and rate > 0 then left = left .. " (" .. Format.duration(nextRank.needed / rate * 3600) .. ")" end
      lines[#lines + 1] = { name .. " to " .. nextRank.rank, progress, left }
    end
  end
  if view.rankPoints then
    local key = Session.RANK_KEY
    local text, rate = rateText(Session.rollingPerHour(s, s.recentRep and s.recentRep[key], now), Format.count)
    lines[#lines + 1] = { "RP (rolling)", text, Format.count(s.rep and s.rep[key] or 0) }
    local rank = view.rank
    if not rank then
      lines[#lines + 1] = { "To next rank", NO_VALUE, NO_VALUE }
    elseif rank.level >= view.topRank then
      lines[#lines + 1] = { "Rank " .. rank.level, "top rank", NO_VALUE }
    else
      -- Laid out like the reputation rows: progress through the rank, then what is left and how long it will take.
      local needed = math.max(0, rank.threshold - rank.earned)
      local left = Format.exact(needed) .. " left"
      if rate and rate > 0 then left = left .. " (" .. Format.duration(needed / rate * 3600) .. ")" end
      lines[#lines + 1] = { "To rank " .. (rank.level + 1),
        Format.exact(rank.earned) .. "/" .. Format.exact(rank.threshold), left }
    end
  end
  if view.petXP then
    local text, rate = rateText(Session.rollingPerHour(s, s.recentPetXP, now), Format.count)
    lines[#lines + 1] = { "Pet XP (rolling)", text, Format.count(s.petXP or 0) }
    local pet = view.pet
    if not pet then
      lines[#lines + 1] = { "Pet", "no pet out", NO_VALUE }
    else
      -- Laid out like the rank row: the pet's level, its progress through it, then what is left and how
      -- long it will take. A pet cannot pass its hunter's level, so at that level the time is left out.
      local progress = pet.xpMax > 0 and Format.exact(pet.xp) .. "/" .. Format.exact(pet.xpMax) or NO_VALUE
      local left
      if pet.level >= view.level then
        left = "at your level"
      elseif pet.xpMax > 0 then
        local needed = math.max(0, pet.xpMax - pet.xp)
        left = Format.exact(needed) .. " left"
        if rate and rate > 0 then left = left .. " (" .. Format.duration(needed / rate * 3600) .. ")" end
      else
        left = NO_VALUE
      end
      lines[#lines + 1] = { "Pet level " .. pet.level, progress, left }
    end
  end
  return lines
end
