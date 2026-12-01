-- AI under a smash (badminton, not tuning): a good defender doesn't just lift a smash back.
-- From mid-back court a rushed lift lands short and hands the smasher another one, so an elite
-- AI blocks or drives straight instead. From the baseline the smasher is stuck at the back,
-- so a straight block wins the exchange.
local Match = require("src.core.match")
local Rally = require("src.core.rally")
local Shots = require("src.core.shots")
local Court = require("src.core.court")
local AI = require("src.core.ai")
local Athletes = require("src.data.athletes")

-- The elite AI's (noise-free) replies to elite smashes from fromY m, the smasher still there.
local function replies(fromY, brain)
  local m = Match.new({ near = Athletes.level(6, "S"), far = Athletes.level(6, "D"), human = { near = true },
                        rng = function() return 0.5 end, server = "near" })
  local R = m.rally
  local S, D = R.players.near, R.players.far
  brain = brain or D.brain
  local seed = 4242
  local function rng() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
  local from = { x = 1.8, y = S.side * fromY }
  local ctx = { stats = S.stats, from = from, h0 = Shots.contactCeiling(S.stats), contact = { state = "ontime" },
                momentum = 0, maxSpeed = S:maxLaunchSpeed() }
  local ev = Shots.evaluate(ctx, { x = 1.85, y = D.side * 3.6 }, "smash")
  local n, lift, cross = 0, 0, 0
  for _ = 1, 80 do
    local res = Shots.execute(ctx, ev, rng)
    if res.outcome == "in" then
      local base = Court.basePos(D.side)
      D.pos, D.delay, D.momentum = { x = base.x + 0.3, y = base.y }, 0, { x = 0, y = 0 }
      local r = Rally.receive(D, res.path, res.dt, res.landing, res.time)
      if r.outcome == "return" then
        S.pos, S.delay, S.momentum = { x = from.x, y = from.y }, 0, { x = 0, y = 0 }
        local d = { hitterKey = "far", kind = "rally", contact = r.a2, from = r.pt, h0 = r.hh, incoming = "smash",
                    prep = r.prep, momentum = 0 }
        d.depth = Court.depthOf(d.from)
        d.options = R:_buildOptions(d)
        local b = {}
        for k, v in pairs(brain) do b[k] = v end
        b.noise, b.anticipation = 0, 0
        local i = AI.choose(R, d, function() return 0 end, b)
        if i then
          local o = d.options[i]
          n = n + 1
          if o.shotId == "lift" or o.shotId == "clear" then lift = lift + 1 end
          if o.eval.cross then cross = cross + 1 end
        end
      end
    end
  end
  return n, lift / math.max(1, n), cross / math.max(1, n)
end

return {
  ["defending a mid-back smash: block or drive straight, don't lift it back"] = function(t)
    local n, lift, cross = replies(5.0)
    t:ok(n >= 20, "enough returns")
    t:ok(lift <= 0.2, string.format("lifts %.0f%%", lift * 100))
    t:ok(cross <= 0.1, string.format("cross %.0f%%", cross * 100))
    local _, naive = replies(5.0, { riskAversion = Athletes.level(6).brain.riskAversion, initiative = 0 })
    t:ok(naive >= 0.5, string.format("without fearing the next smash it would lift (%.0f%%)", naive * 100))
  end,

  ["defending a baseline smash: the smasher is stuck at the back, no lift"] = function(t)
    local n, lift, cross = replies(6.5)
    t:ok(n >= 40, "enough returns")
    t:ok(lift <= 0.2, string.format("lifts %.0f%%", lift * 100))
    t:ok(cross <= 0.1, string.format("cross %.0f%%", cross * 100))
  end,
}
