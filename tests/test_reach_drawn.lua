-- What is drawn matches the reach the rules allow: on a returned smash (often a stretch, often
-- a backhand) the drawn racket head is at the shuttle and on the side of the body it is on
-- (src/view/animator.lua stance + src/view/figure.lua aimedRacket).
local Shots = require("src.core.shots")
local Rally = require("src.core.rally")
local Athlete = require("src.core.athlete")
local Athletes = require("src.data.athletes")
local Court = require("src.core.court")
local Layout = require("src.config.layout")
local Camera = require("src.view.camera")
local Animator = require("src.view.animator")
local Figure = require("src.view.figure")

local cam = Camera.new(Layout.camera)

-- Elite smashes from the far left at a defender slightly left of centre; the drawn pose at
-- contact for every return: gap (sprite metres) between racket head and shuttle, and whether
-- the racket is on the shuttle's side of the body.
local function returns(fromY, tx)
  local seed = 777
  local function rng() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
  local hitter = Athlete.new(Athletes.level(6, "H"), -1)
  local ctx = { stats = hitter.stats, from = { x = -1.8, y = -fromY }, h0 = Shots.contactCeiling(hitter.stats),
                contact = { state = "ontime" }, momentum = 0, maxSpeed = hitter:maxLaunchSpeed() }
  local ev = Shots.evaluate(ctx, { x = tx, y = 3.6 }, "smash")
  local out = {}
  for _ = 1, 80 do
    local res = Shots.execute(ctx, ev, rng)
    if res.outcome == "in" then
      local d = Athlete.new(Athletes.level(6, "D"), 1)
      d.pos = { x = -0.3, y = Court.BASE_Y }
      local r = Rally.receive(d, res.path, res.dt, res.landing, res.time)
      if r.outcome == "return" then
        local anim = Animator.new(1)
        local dx, dy = r.a2.bodyDest.x - d.pos.x, r.a2.bodyDest.y - d.pos.y
        local len = math.sqrt(dx * dx + dy * dy)
        anim.dir = len > 1e-6 and { x = dx / len, y = dy / len } or { x = 0, y = -1 }
        anim.lunge, anim.kind, anim.stretch = 1, r.a2.state == "stretched" and "overreach" or "controlled", r.a2.stretch or 0
        anim.h, anim.contact, anim.aimW = r.hh, { x = r.pt.x, y = r.pt.y, h = r.hh }, 1
        local st = anim:stance({ pos = r.a2.bodyDest, side = 1 }, cam)
        local f = Figure.stance(cam, st, 1)
        local cx, cy = cam:project(r.pt.x, r.pt.y, r.hh)
        out[#out + 1] = { gap = math.sqrt((f.headCX - cx) ^ 2 + (f.headCY - cy) ^ 2) / f.k,
                          side = (cx - f.shoulderMidX) * (f.headCX - f.shoulderMidX) >= 0, stretch = r.a2.stretch or 0 }
      end
    end
  end
  return out
end

return {
  ["a returned smash is drawn with the racket head at the shuttle, forehand or backhand"] = function(t)
    for _, c in ipairs({ { 6.5, -1.85, "baseline straight (backhand)" }, { 6.5, 1.85, "baseline cross" },
                         { 5.0, -1.85, "mid-back straight" }, { 5.0, 1.85, "mid-back cross" } }) do
      local list = returns(c[1], c[2])
      t:ok(#list >= 10, c[3] .. ": enough returns")
      local worst, stretched = 0, 0
      for _, r in ipairs(list) do
        t:ok(r.side, c[3] .. ": racket on the shuttle's side")
        worst = math.max(worst, r.gap)
        if r.stretch > 0 then stretched = stretched + 1 end
      end
      t:ok(worst <= 0.15, string.format("%s: racket head %.2f m from the shuttle", c[3], worst))
      t:ok(stretched > 0, c[3] .. ": includes stretched returns")
    end
  end,
}
