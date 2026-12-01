-- Smash rules of thumb (badminton, not tuning): numbers in src/data may move, these must hold.
--   * A prepared full smash from the doubles long service line lands past mid-court and
--     before the far doubles long service line, with room over the tape.
--   * He would rather aim deeper than slow down: full power whenever a landing in court allows it.
--   * An elite player's prepared smash rarely misses.
--   * Elite vs elite, smasher on the left, defender at base a little left of the centre line:
--     a full smash from the baseline is no threat (80-90% come back); from mid-back court
--     (before the doubles long service line) about half come back, at a huge stretch.
--   * A drive is a real drive: an elite one from mid-court is in the far mid-court in about half
--     a second, much faster than a clear and slower than a smash, and stays in court.
-- The thresholds below are the rules themselves, so they are written here, not read from data.
local Shots = require("src.core.shots")
local Court = require("src.core.court")
local Curve = require("src.core.curve")
local S = require("src.data.stats")
local Body = require("src.core.body")
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local Rally = require("src.core.rally")
local AI = require("src.core.ai")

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
            local deep = smash(L, { x = x, y = back }, { x = -x, y = -Shots.data.types.smash.power.maxY })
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

  ["elite smash defence: from the baseline no threat, from mid-back half come back at a huge stretch"] = function(t)
    local function defend(fromY)
      local seed = 12345
      local function rng() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
      local hitter = Athlete.new(Athletes.level(6, "H"), -1)
      local from = { x = -1.8, y = -fromY }
      local ctx = { stats = hitter.stats, from = from, h0 = Shots.contactCeiling(hitter.stats),
                    contact = { state = "ontime" }, momentum = 0, maxSpeed = hitter:maxLaunchSpeed() }
      local ev = Shots.evaluate(ctx, { x = -1.85, y = 3.6 }, "smash")   -- straight
      local n, back, stretch, reached = 0, 0, 0, 0
      for _ = 1, 200 do
        local res = Shots.execute(ctx, ev, rng)
        if res.outcome == "in" then
          n = n + 1
          local d = Athlete.new(Athletes.level(6, "D"), 1)
          d.pos = { x = -0.3, y = Court.BASE_Y }
          local r = Rally.receive(d, res.path, res.dt, res.landing, res.time)
          if r.outcome == "return" then
            reached = reached + 1
            stretch = stretch + (r.a2.stretch or 0)
            back = back + AI.replyQuality(d, r, "smash")
          end
        end
      end
      return back / n, stretch / math.max(1, reached)
    end
    local p = defend(6.5)
    t:ok(p >= 0.75 and p <= 0.95, string.format("from the baseline: %.0f%% come back", p * 100))
    local q, s = defend(5.0)
    t:ok(q >= 0.35 and q <= 0.65, string.format("from mid-back: %.0f%% come back", q * 100))
    t:ok(s >= 0.6, string.format("from mid-back: mean stretch %.2f", s))
  end,

  ["rushed by a smash: straight block safe, cross block / drive risky, cross lift almost impossible"] = function(t)
    local function replies(reaction)
      local seed = 777
      local function rng() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
      local hitter = Athlete.new(Athletes.level(6, "H"), -1)
      local ctx = { stats = hitter.stats, from = { x = -1.8, y = -6.5 }, h0 = Shots.contactCeiling(hitter.stats),
                    contact = { state = "ontime" }, momentum = 0, maxSpeed = hitter:maxLaunchSpeed() }
      local ev = Shots.evaluate(ctx, { x = -1.85, y = 3.6 }, "smash")
      local sum, cnt = {}, {}
      for _ = 1, 120 do
        local res = Shots.execute(ctx, ev, rng)
        if res.outcome == "in" then
          local d = Athlete.new(Athletes.level(6, "D"), 1)
          if reaction then
            local s = {}
            for k, v in pairs(d.stats) do s[k] = v end
            s.reaction, d.stats = reaction, s        -- a copy: the level table is shared
          end
          d.pos = { x = -0.3, y = Court.BASE_Y }
          local r = Rally.receive(d, res.path, res.dt, res.landing, res.time)
          if r.outcome == "return" then
            local c2 = { stats = d.stats, from = r.pt, h0 = r.hh, contact = r.a2, incoming = "smash", prep = r.prep,
                         momentum = 0, maxSpeed = d:maxLaunchSpeed() }
            for _, z in ipairs(Court.ZONES) do
              local e = Shots.evaluate(c2, Court.zonePos(z, -d.side), Shots.shotFor(r.hh, z.depth, d.stats, r.a2, r.pt))
              local k = (e.cross and "cross " or "straight ") .. z.depth
              sum[k] = (sum[k] or 0) + (e.available and e.success or 0)
              cnt[k] = (cnt[k] or 0) + 1
            end
          end
        end
      end
      local out = {}
      for k, s in pairs(sum) do out[k] = s / cnt[k] end
      return out
    end
    local m = replies()
    local function pct(k) return string.format("%s %.0f%%", k, (m[k] or 0) * 100) end
    t:ok(m["straight front"] >= 0.7, pct("straight front") .. ": a straight block is safe")
    t:ok(m["straight back"] >= 0.9, pct("straight back"))
    t:ok(m["cross front"] >= 0.35 and m["cross front"] <= 0.65, pct("cross front") .. ": a cross block is a gamble")
    t:ok(m["cross mid"] >= 0.35 and m["cross mid"] <= 0.65, pct("cross mid") .. ": a cross drive is a gamble")
    t:ok(m["cross back"] <= 0.15, pct("cross back") .. ": no time to swing a cross lift")
    local slow = replies(5)                      -- the same player with a slower reaction
    t:ok(slow["cross front"] < m["cross front"] - 0.05,
      string.format("slower reaction, less room to cross (%.0f%% vs %.0f%%)", slow["cross front"] * 100, m["cross front"] * 100))
  end,

  ["plenty of time to prepare: no rush"] = function(t)
    t:near(Shots.rush(nil), 0, 1e-12, "no prep given")
    t:near(Shots.rush(Shots.data.rush.calm), 0, 1e-12, "calm")
    t:near(Shots.rush(Shots.data.rush.full), 1, 1e-12, "full")
    local st = stats(6)
    local ctx = { stats = st, from = { x = 1.8, y = 5.6 }, h0 = 2.0, contact = { state = "ontime" }, momentum = 0,
                  maxSpeed = Curve.at(S.power, 6) }
    local calm = Shots.evaluate(ctx, { x = -1.85, y = -5.8 }, "clear")
    ctx.prep = 2.0
    local slow = Shots.evaluate(ctx, { x = -1.85, y = -5.8 }, "clear")
    t:near(slow.success, calm.success, 1e-9, "a clear gives seconds: cross is as usual")
  end,

  ["an elite drive is fast and flat: far mid-court in about half a second, between a clear and a smash"] = function(t)
    local st = stats(10)
    local function shot(id, from, h0, target)
      local ctx = { stats = st, from = from, h0 = h0, contact = { state = "ontime" }, momentum = 0,
                    maxSpeed = Curve.at(S.power, 10) }
      return Shots.evaluate(ctx, target, id)
    end
    local function reach(ev, depth)          -- time until it is `depth` m past the net
      for i = 2, #ev.path do if ev.path[i].y <= -depth then return (i - 1) * require("src.core.trajectory").config.dt end end
      return math.huge
    end
    for _, h0 in ipairs({ 1.5, 1.2 }) do
      local drive = shot("drive", { x = 1.5, y = 3.6 }, h0, { x = 1.85, y = -3.6 })
      local tag = string.format("drive from %.1f m", h0)
      t:ok(drive.available and drive.success >= 0.9, tag .. string.format(": %.0f%% in", (drive.success or 0) * 100))
      t:ok(reach(drive, 3.6) <= 0.6, string.format("%s: far mid-court after %.2f s", tag, reach(drive, 3.6)))
      t:ok(math.abs(drive.target.y) <= Court.LENGTH, tag .. ": lands in court")
      local smash = shot("smash", { x = 1.5, y = 3.6 }, 2.8, { x = 1.85, y = -3.6 })
      local clear = shot("clear", { x = 1.5, y = 3.6 }, h0, { x = 1.85, y = -6.2 })
      t:ok(smash.speed > drive.speed and reach(smash, 3.6) < reach(drive, 3.6), string.format("%s: %.0f m/s, slower than the smash (%.0f)", tag, drive.speed, smash.speed))
      t:ok(reach(drive, 3.6) < reach(clear, 3.6), tag .. ": gets there before a clear")
    end
  end,

  ["from below the tape the mid-court option is a fast flat lift, not a soft push"] = function(t)
    local st = stats(10)
    t:ok(Shots.typeFor(0.9, "mid") == "flat_lift", "low contact, mid-court target = flat lift")
    local function reach(ev, depth)
      for i = 2, #ev.path do if ev.path[i].y <= -depth then return (i - 1) * require("src.core.trajectory").config.dt end end
      return math.huge
    end
    for _, c in ipairs({ { 0.9, 1.8 }, { 1.05, 3.0 } }) do
      local ctx = { stats = st, from = { x = -1.6, y = c[2] }, h0 = c[1], contact = { state = "ontime" }, momentum = 0,
                    maxSpeed = Curve.at(S.power, 10) }
      local flat = Shots.evaluate(ctx, { x = -1.85, y = -3.6 }, "flat_lift")
      local high = Shots.evaluate(ctx, { x = -1.85, y = -6.2 }, "lift")
      local tag = string.format("contact %.2f m, %.1f m from the net", c[1], c[2])
      t:ok(flat.available and flat.success >= 0.9, tag .. string.format(": %.0f%% in", (flat.success or 0) * 100))
      t:ok(reach(flat, 3.6) <= 0.6, string.format("%s: far mid-court after %.2f s", tag, reach(flat, 3.6)))
      t:ok(flat.flight < high.flight * 0.75, string.format("%s: down in %.2f s, a high lift %.2f s", tag, flat.flight, high.flight))
      t:ok(math.abs(flat.target.y) <= Court.LENGTH, tag .. ": lands in court")
    end
  end,


  ["nobody returns a full smash standing on the service line: you need mid-court or deeper"] = function(t)
    local function back(defY)
      local seed = 4242
      local function rng() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
      local hitter = Athlete.new(Athletes.level(6, "H"), -1)
      local ctx = { stats = hitter.stats, from = { x = -1.8, y = -5.9 }, h0 = Shots.contactCeiling(hitter.stats),
                    contact = { state = "ontime" }, momentum = 0, maxSpeed = hitter:maxLaunchSpeed() }
      local ev = Shots.evaluate(ctx, { x = -1.85, y = 3.6 }, "smash")
      local n, ok = 0, 0
      for _ = 1, 100 do
        local res = Shots.execute(ctx, ev, rng)
        if res.outcome == "in" then
          n = n + 1
          local d = Athlete.new(Athletes.level(6, "D"), 1)
          d.pos = { x = -0.3, y = defY }
          if Rally.receive(d, res.path, res.dt, res.landing, res.time).outcome == "return" then ok = ok + 1 end
        end
      end
      return ok / n
    end
    local short = back(Court.SHORT_SERVICE + 0.1)
    t:ok(short <= 0.2, string.format("from the service line he reaches %.0f%% (rarely worth the risk)", short * 100))
    local mid = back(Court.BASE_Y)
    t:ok(mid >= 0.5, string.format("from mid-court he reaches %.0f%%", mid * 100))
  end,
}
