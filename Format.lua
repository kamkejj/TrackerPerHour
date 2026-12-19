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
--         reps = a list of { key, label } for the reputation rows to show, in order;
--         rankPoints = show the rank points rows; rank = the PvP rank as Session.rank takes it, or nil
--         if the client does not say; topRank = the highest rank there is }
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
    local key = rep[1]
    local recent, total = s.recentRep and s.recentRep[key], s.rep and s.rep[key] or 0
    lines[#lines + 1] = { rep[2] .. " (rolling)", rateText(Session.rollingPerHour(s, recent, now), Format.count),
      Format.count(total) }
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
      -- Ranks need a few thousand points at most, so the exact number fits.
      local needed = math.max(0, rank.threshold - rank.earned)
      local eta = rate and rate > 0 and Format.duration(needed / rate * 3600) or NO_VALUE
      lines[#lines + 1] = { "To rank " .. (rank.level + 1), string.format("%d RP", needed), eta }
    end
  end
  return lines
end
