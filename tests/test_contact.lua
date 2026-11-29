-- Which shot a contact is (by height, not court depth) and how high he meets the shuttle
-- (src/core/shots.lua bandOf / typeFor, src/core/rally.lua Rally.receive).
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local Rally = require("src.core.rally")
local Shots = require("src.core.shots")
local Traj = require("src.core.trajectory")
local Body = require("src.core.body")

-- A shuttle hit from `from` (h0 high) to land at `land`, flown with the match physics.
local function flight(from, h0, land, spec)
  local dx, dy = land.x - from.x, land.y - from.y
  local dist = math.sqrt(dx * dx + dy * dy)
  local netS = -from.y / (dy / dist)
  local sol = Traj.solve(h0, dist, netS, spec)
  local rec = Traj.fly(h0, sol.speed * math.cos(sol.angle), sol.speed * math.sin(sol.angle), netS, { record = true })
  local path = Shots.worldPath(from, dx / dist, dy / dist, rec.points)
  return path, (#path - 1) * Traj.config.dt
end

local function player(level, pos)
  local a = Athlete.new(Athletes.level(level, "T"), 1)
  a.pos = { x = pos.x, y = pos.y }
  return a
end

return {
  ["the shot is named by contact height: a high ball in mid-court is a smash, a low one at the back a lift"] = function(t)
    t:ok(Shots.bandOf(2.3) == "overhead" and Shots.bandOf(1.3) == "middle" and Shots.bandOf(0.6) == "low", "bands")
    t:ok(Shots.typeFor(2.3, "mid") == "smash", "overhead to mid = smash")
    t:ok(Shots.typeFor(2.3, "front") == "drop" and Shots.typeFor(2.3, "back") == "clear", "overhead drop / clear")
    t:ok(Shots.typeFor(1.4, "mid") == "drive", "middle height to mid = drive")
    t:ok(Shots.typeFor(0.6, "back") == "lift" and Shots.typeFor(0.6, "front") == "net", "low lift / net")
    t:ok(Shots.data.bands.overhead <= Shots.data.types.smash.minContact, "every smashable contact is overhead")
  end,

  ["early under a short lift: he takes it high and can smash from mid-court"] = function(t)
    local land = { x = 0.8, y = 3.6 }                        -- mid-court on the near side
    local path, time = flight({ x = 0, y = -2.0 }, 0.6, land, { kind = "apex", apex = 4.5 })
    local p = player(5, { x = land.x - Body.HIT_LEFT, y = land.y + Body.HIT_BEHIND })   -- already waiting there
    local r = Rally.receive(p, path, Traj.config.dt, land, time)
    t:ok(r.outcome == "return", "returned")
    t:ok(r.hh >= Shots.data.types.smash.minContact, string.format("met high (%.2f m)", r.hh))
    t:ok(r.hh <= Shots.contactCeiling(p.stats) + 1e-9, "no higher than his overhead technique allows")
    t:ok(Shots.typeFor(r.hh, "mid") == "smash", "so it's a smash")
  end,

  ["a beginner can't take it high: no overhead technique, no smash"] = function(t)
    local land = { x = 0.8, y = 3.6 }
    local path, time = flight({ x = 0, y = -2.0 }, 0.6, land, { kind = "apex", apex = 4.5 })
    local p = player(1, { x = land.x - Body.HIT_LEFT, y = land.y + Body.HIT_BEHIND })
    local r = Rally.receive(p, path, Traj.config.dt, land, time)
    t:ok(r.hh <= Shots.contactCeiling(p.stats) + 1e-9, string.format("capped (%.2f m)", r.hh))
    t:ok(r.hh < Shots.data.types.smash.minContact, "too low to smash")
  end,

  ["a flat drive stays a drive: early or not, it never comes higher on his side"] = function(t)
    local land = { x = 1.5, y = 4.6 }
    local path, time = flight({ x = 1.0, y = -3.5 }, 1.3, land, { kind = "net", clearance = 0.25 })
    local p = player(5, { x = 1.5 - Body.HIT_LEFT, y = 3.0 })
    local r = Rally.receive(p, path, Traj.config.dt, land, time)
    t:ok(r.outcome == "return", "returned")
    t:ok(Shots.bandOf(r.hh) ~= "overhead", string.format("not overhead (%.2f m)", r.hh))
  end,
}
