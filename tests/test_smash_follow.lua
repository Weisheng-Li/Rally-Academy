-- Smash follow-through (data/momentum.lua smashFollow): after a smash you land moving along
-- the smash line, so you recover faster along it (toward a straight block after a straight
-- smash) and slower against it.
local Match = require("src.core.match")
local Court = require("src.core.court")
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local M = require("src.data.momentum")

local function elite()
  local m = Match.new({ near = Athletes.level(6, "S"), far = Athletes.level(6, "D"), human = { near = true },
                        rng = function() return 0.5 end, server = "near" })
  return m.rally
end

return {
  ["smash follow-through: recovery reaches further along the smash line, less against it"] = function(t)
    local R = elite()
    local S = R.players.near
    S.momentum = { x = 0, y = 0 }
    local fwd = { x = 0, y = -S.side * M.smashFollow }            -- straight at the net
    local along = S:recoveryRadius(0, -S.side, 0.8, 0.25, fwd)
    local back = S:recoveryRadius(0, S.side, 0.8, 0.25, fwd)
    local flat = S:recoveryRadius(0, -S.side, 0.8, 0.25)
    t:ok(along > flat + 0.2, string.format("forward %.2f m vs %.2f balanced", along, flat))
    t:ok(back < flat - 0.2, string.format("back %.2f m vs %.2f balanced", back, flat))
    t:near(S:momentumSize(), 0, 1e-12, "predicting leaves his momentum alone")
  end,

  ["smash follow-through: a smash carries him along its line, other shots recover balanced"] = function(t)
    local R = elite()
    local S = R.players.near
    local from = { x = 1.8, y = S.side * 5.0 }
    S.pos = { x = from.x, y = from.y }
    local d = { hitterKey = "near", kind = "rally", contact = { state = "ontime", stretch = 0 }, from = from,
                h0 = 2.6, incoming = "lift", prep = 1, momentum = 0 }
    d.depth = Court.depthOf(from)
    d.options = R:_buildOptions(d)
    local smash, other
    for i, o in ipairs(d.options) do
      if not o.disabled then
        if o.shotId == "smash" and not smash then smash = i end
        if o.shotId ~= "smash" and not other then other = i end
      end
    end
    t:ok(smash ~= nil, "a smash is on offer from mid-back")
    local o = d.options[smash]
    t:ok(o.follow ~= nil, "smash option carries a follow-through")
    if other then t:ok(d.options[other].follow == nil, "other shots don't") end
    R.decision, R.phase = d, "decide"
    R:commit(smash, Court.basePos(S.side))
    local dx, dy = o.pos.x - from.x, o.pos.y - from.y
    local l = math.sqrt(dx * dx + dy * dy)
    local m = S.momentum
    t:near(m.x * dx / l + m.y * dy / l, M.smashFollow, 1e-9, "momentum along the smash line")
    t:ok(not S.balanced, "the recovery move starts carrying it")
  end,
}
