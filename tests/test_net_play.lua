-- Net play rules of thumb (badminton, not tuning):
--   * A lift from right at the net can't reach the back: it goes up steeply and lands short.
--   * Met close to the net above the tape, the shuttle gets killed.
local Shots = require("src.core.shots")
local Rally = require("src.core.rally")
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local AI = require("src.core.ai")

local function seeded(seed)
  return function() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
end

local function elite(side) return Athlete.new(Athletes.level(6, "T"), side) end

return {
  ["a lift from right at the net lands short; from a step back it reaches the baseline"] = function(t)
    local p = elite(1)
    local function lift(off, h0)
      local ctx = { stats = p.stats, from = { x = 1.5, y = off }, h0 = h0, contact = { state = "ontime" }, momentum = 0.5,
                    maxSpeed = p:maxLaunchSpeed() }
      return Shots.evaluate(ctx, { x = 1.85, y = -6.2 }, "lift")
    end
    local close = lift(0.3, 0.4)
    t:ok(close.available, "still playable: " .. tostring(close.reason))
    t:ok(math.abs(close.target.y) <= 4.6, string.format("0.3 m off the net lands %.1f m deep", math.abs(close.target.y)))
    local far = lift(1.5, 0.6)
    t:ok(far.available and math.abs(far.target.y) >= 6.0, string.format("1.5 m off the net lands %.1f m deep", math.abs(far.target.y)))
  end,

  ["met close to the net above the tape: a net kill, almost never returned"] = function(t)
    local p = elite(1)
    local from = { x = 1.0, y = 0.3 }
    t:ok(Shots.shotFor(1.8, "front", p.stats, { state = "early" }, from) == "net_kill", "front target is a kill")
    t:ok(Shots.shotFor(1.4, "front", p.stats, { state = "early" }, from) ~= "net_kill", "below the tape: no kill")
    t:ok(Shots.shotFor(1.8, "front", p.stats, { state = "early" }, { x = 1.0, y = 2.0 }) ~= "net_kill", "far from the net: no kill")
    local ctx = { stats = p.stats, from = from, h0 = 1.8, contact = { state = "early" }, momentum = 0.5, maxSpeed = p:maxLaunchSpeed() }
    local ev = Shots.evaluate(ctx, { x = 1.85, y = -1.5 }, "net_kill")
    t:ok(ev.available and ev.success >= 0.9, string.format("kill %.0f%% in", (ev.success or 0) * 100))
    local rng, n, back = seeded(42), 0, 0
    for _ = 1, 60 do
      local res = Shots.execute(ctx, ev, rng)
      if res.outcome == "in" then
        n = n + 1
        local d = elite(-1); d.pos = { x = 0, y = -3.6 }
        local r = Rally.receive(d, res.path, res.dt, res.landing, res.time)
        if r.outcome == "return" then back = back + AI.replyQuality(d, r, "net_kill") end
      end
    end
    t:ok(back / n <= 0.2, string.format("defender at base gets %.0f%% back", back / n * 100))
  end,

}
