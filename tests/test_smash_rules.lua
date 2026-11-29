-- Smash rules of thumb (badminton, not tuning): numbers in src/data may move, these must hold.
--   * A prepared full smash from the doubles long service line lands past mid-court and
--     before the far doubles long service line, with room over the tape.
--   * He would rather aim deeper than slow down: full power whenever a landing in court allows it.
--   * An elite player's prepared smash rarely misses.
-- The thresholds below are the rules themselves, so they are written here, not read from data.
local Shots = require("src.core.shots")
local Court = require("src.core.court")
local Curve = require("src.core.curve")
local S = require("src.data.stats")
local Body = require("src.core.body")

local MID = Court.LENGTH / 2                 -- 3.35 m: mid-court
local DSL = Court.LONG_SERVICE_DOUBLES       -- 5.94 m: doubles long service line
local ROOM = 0.10                            -- m over the tape: "decent room"

-- An all-round level-L player (technique = power = L).
local function stats(L)
  return { clear = L, lift = L, drop = L, net = L, drive = L, smash = L, power = L,
           speed = L, legs = L, reach = L, reaction = L, recovery = L, stamina = L }
end

-- Prepared smash: met as high as his overhead allows, on time, no momentum.
local function smash(L, from, target)
  local st = stats(L)
  local ctx = { stats = st, from = from, h0 = Shots.contactCeiling(st), contact = { state = "ontime" },
                momentum = 0, maxSpeed = Curve.at(S.power, L) }
  return Shots.evaluate(ctx, target, "smash"), ctx
end

local function smashers()
  local out = {}
  for L = 1, 10 do
    if Shots.contactCeiling(stats(L)) >= Shots.data.types.smash.minContact then out[#out + 1] = L end
  end
  return out
end

-- straight and cross from both sides plus the middle, from the near doubles long service line
local LINES = {
  { from = { x = 0, y = DSL }, to = { x = 0, y = -3.6 }, name = "middle" },
  { from = { x = 1.8, y = DSL }, to = { x = 1.8, y = -3.6 }, name = "straight right" },
  { from = { x = -1.8, y = DSL }, to = { x = -1.8, y = -3.6 }, name = "straight left" },
  { from = { x = 1.8, y = DSL }, to = { x = -1.8, y = -3.6 }, name = "cross right" },
  { from = { x = -1.8, y = DSL }, to = { x = 1.8, y = -3.6 }, name = "cross left" },
}

return {
  ["an elite overhead is met near full reach (real players: ~2.7-2.9 m standing)"] = function(t)
    local h = Shots.contactCeiling(stats(10))
    t:ok(h >= 2.7, string.format("Lv10 contact %.2f m", h))
    t:ok(h <= Body.MAX_REACH + 1e-9, string.format("Lv10 contact %.2f m above reach %.2f m", h, Body.MAX_REACH))
  end,

  ["a full smash from the doubles long service line lands between mid-court and the far one, clear of the tape"] = function(t)
    local levels = smashers()
    t:ok(#levels >= 6, "most levels can smash")
    for _, L in ipairs(levels) do
      for _, ln in ipairs(LINES) do
        local ev, ctx = smash(L, ln.from, ln.to)
        local tag = string.format("Lv%d %s", L, ln.name)
        t:ok(ev.available, tag .. ": " .. tostring(ev.reason))
        t:ok(ev.speed >= ctx.maxSpeed - 1e-6, string.format("%s: full power (%.0f of %.0f m/s)", tag, ev.speed, ctx.maxSpeed))
        local d = math.abs(ev.target.y)
        t:ok(d >= MID and d <= DSL, string.format("%s: lands %.2f m deep", tag, d))
        t:ok(ev.overNet >= ROOM - 1e-6, string.format("%s: %.0f cm over the tape", tag, ev.overNet * 100))
      end
    end
  end,

  ["deeper rather than slower: never slowed while a deeper landing in court would do"] = function(t)
    for _, L in ipairs(smashers()) do
      for back = 2.5, Court.LENGTH, 0.5 do
        for _, x in ipairs({ -2, 0, 2 }) do
          local ev, ctx = smash(L, { x = x, y = back }, { x = -x, y = -3.6 })
          if ev.available and ev.speed < ctx.maxSpeed - 1e-6 then
            -- slowed: then even full power to the deepest landing allowed has too little room
            local deep = smash(L, { x = x, y = back }, { x = -x, y = -Shots.data.smashDepth.maxY })
            t:ok(deep.speed < ctx.maxSpeed - 1e-6,
              string.format("Lv%d from %.1f m: slowed to %.0f m/s but full power fits deeper", L, back, ev.speed))
          end
          if ev.available then
            t:ok(math.abs(ev.target.y) <= DSL, string.format("Lv%d from %.1f m: aimed %.2f m deep", L, back, math.abs(ev.target.y)))
          end
        end
      end
    end
  end,

  ["an elite prepared smash rarely misses"] = function(t)
    for _, ln in ipairs(LINES) do
      local ev = smash(10, ln.from, ln.to)
      t:ok(ev.success >= 0.9, string.format("%s: %.0f%% in (net %.0f%%)", ln.name, ev.success * 100, (ev.pNet or 0) * 100))
    end
    local ev = smash(10, { x = 1.2, y = 3.0 }, { x = 1.2, y = -3.6 })   -- early, from mid-court
    t:ok(ev.success >= 0.9, string.format("from mid-court: %.0f%% in (net %.0f%%)", ev.success * 100, (ev.pNet or 0) * 100))
  end,
}
