-- Quick-match builds (data/athletes.lua A.builds): Elite with one standout trait.
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local Shots = require("src.core.shots")
local M = require("src.data.momentum")

local function build(key)
  for i, b in ipairs(Athletes.builds) do
    if b.key == key then return Athletes.entry(#Athletes.levels + i) end
  end
end

return {
  ["builds: listed after the levels, Elite stats, one trait each"] = function(t)
    t:ok(Athletes.entries() == #Athletes.levels + #Athletes.builds, "entries = levels + builds")
    t:ok(Athletes.entry(1).traits == nil, "levels have no traits")
    for _, k in ipairs({ "engine", "wall", "attacker" }) do
      local d = build(k)
      t:ok(d and d.stats == Athletes.levels[#Athletes.levels].stats and d.traits, k .. ": Elite stats + a trait")
    end
  end,

  ["builds: the Engine's heart rate barely rises"] = function(t)
    local e, n = Athlete.new(build("engine"), 1), Athlete.new(Athletes.level(6), 1)
    for _ = 1, 60 do e:heartStep(1 / 60, e:baseSpeed()); n:heartStep(1 / 60, n:baseSpeed()) end
    t:ok(e.hr - e.hrStart < (n.hr - n.hrStart) * 0.3, string.format("1 s sprint +%.0f vs +%.0f bpm", e.hr - e.hrStart, n.hr - n.hrStart))
  end,

  ["builds: the Wall returns a smash with far less wobble"] = function(t)
    local d = build("wall")
    local ctx = { stats = d.stats, from = { x = -1.0, y = 4.0 }, h0 = 1.0, contact = { state = "ontime" }, incoming = "smash",
                  prep = 0.3, momentum = 0, maxSpeed = 20, traits = d.traits }
    local w = Shots.evaluate(ctx, { x = 1.5, y = -2.0 }, "block")
    ctx.traits = nil
    local e = Shots.evaluate(ctx, { x = 1.5, y = -2.0 }, "block")
    t:ok(w.success > e.success, string.format("cross block %.0f%% vs %.0f%%", w.success * 100, e.success * 100))
  end,

  ["builds: the Attacker follows his smash in harder"] = function(t)
    local a, n = Athlete.new(build("attacker"), 1), Athlete.new(Athletes.level(6), 1)
    local fa = a:followFor({ x = 0, y = 5 }, { x = 0, y = -4 })
    local fn = n:followFor({ x = 0, y = 5 }, { x = 0, y = -4 })
    t:near(math.abs(fn.y), M.smashFollow, 1e-9, "default follow-through")
    t:ok(math.abs(fa.y) > math.abs(fn.y) + 1, string.format("%.1f vs %.1f m/s", math.abs(fa.y), math.abs(fn.y)))
  end,
}
