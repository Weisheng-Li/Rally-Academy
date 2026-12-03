-- Shot evaluation for the game: stats + situation -> physics shot model -> success %,
-- breakdown factors, preview path and landing spread. Also executes the one real hit.
-- Pure Lua (no love.*).
local Data = require("src.data.shots")
local Traj = require("src.core.trajectory")
local SM = require("src.core.shot_model")

local Body = require("src.core.body")
local Curve = require("src.core.curve")

local Shots = { data = Data }

local function lerp(a, b, t) return a + (b - a) * t end

-- Contact height band: "overhead" | "middle" | "low" (Data.bands).
function Shots.bandOf(h)
  if h >= Data.bands.overhead then return "overhead" end
  if h < Data.bands.low then return "low" end
  return "middle"
end

-- Shot type for a contact at height h aimed at a zone of depth toDepth.
function Shots.typeFor(h, toDepth) return Data.matrix[Shots.bandOf(h)][toDepth] end

-- The shot he plays: typeFor, a net kill to the front when he meets it close to the net and
-- above the tape (Data.netKill), upgraded (Data.upgrades) when his technique allows and he is
-- not stretched. stats / contact / from (ground contact point) optional.
function Shots.shotFor(h, toDepth, stats, contact, from)
  local K = Data.netKill
  if toDepth == "front" and from and math.abs(from.y) <= K.within and h >= Traj.config.netHeight + K.above then
    return "net_kill"
  end
  local id = Shots.typeFor(h, toDepth)
  local up = Data.upgrades[id]
  if up and stats and (stats[up.skill] or 0) >= up.level and not (contact and contact.state == "stretched") then
    return up.shot
  end
  return id
end

local TQ = Data.technique
local function tq(curve, level) return Curve.at(TQ[curve], level or 5) end

-- Highest contact this player can make: beginners have no overhead (mean of clear, drop, smash).
function Shots.contactCeiling(stats)
  if not stats then return math.huge end
  local o = ((stats.clear or 5) + (stats.drop or 5) + (stats.smash or 5)) / 3
  return tq("contactCeiling", o)
end

-- contact = { state = "early"|"ontime"|"stretched", stretch = 0..1 }; stats caps it (optional)
function Shots.contactHeight(depth, contact, stats)
  local t = Data.contactHeight[depth]
  local h = t.ontime
  if contact.state == "early" then h = t.early
  elseif contact.state == "stretched" then h = lerp(t.ontime, t.stretched, contact.stretch) end
  return math.min(h, Shots.contactCeiling(stats))
end

function Shots.techniqueMul(level) return tq("wobble", level) end

-- level: technique of the shot's family (being late hurts less with a good technique)
function Shots.timingMul(contact, level)
  local m = Data.timingMul
  if contact.state == "early" then return m.early end
  if contact.state == "stretched" then return lerp(1, tq("late", level), contact.stretch) end
  return m.ontime
end

-- Convert a recorded (s, z) flight to world points {x, y, h} along a ground direction.
function Shots.worldPath(from, dx, dy, pts)
  local out = {}
  for i = 1, #pts, 2 do
    out[#out + 1] = { x = from.x + dx * pts[i], y = from.y + dy * pts[i], h = math.max(0, pts[i + 1]) }
  end
  return out
end

local function isSided(from) return math.abs(from.x) > 0.5 end

-- How rushed a contact is, 0..1, from prep (s between reading the shot and meeting it; nil = calm).
function Shots.rush(prep)
  if not prep then return 0 end
  local R = Data.rush
  return math.max(0, math.min(1, (R.calm - prep) / (R.calm - R.full)))
end

-- ctx: { stats, from = ground pos, h0, contact = {state, stretch}, incoming = shotId|nil,
--        prep = s to prepare after reading it (nil = calm, Shots.rush),
--        momentum (unused by the shot), maxSpeed, court = landing area (optional) }
function Shots.evaluate(ctx, target, shotId)
  local def = Data.types[shotId]
  local stats = ctx.stats
  local lvl = stats[def.skill] or 5
  local factors = {}
  local function factor(label, value, effect) factors[#factors + 1] = { label = label, value = value, effect = effect } end

  local tech = Shots.techniqueMul(lvl)
  local mid = Shots.techniqueMul(5)
  factor(string.format("%s technique Lv%d", Data.skillNames[def.skill], lvl), string.format("wobble x%.2f", tech),
    tech < mid and "good" or (tech > mid and "bad" or nil))
  local tm = Shots.timingMul(ctx.contact, lvl)
  if ctx.contact.state == "early" then
    factor("Early contact (high)", string.format("wobble x%.2f", tm), "good")
  elseif ctx.contact.state == "stretched" then
    factor(string.format("Stretched %d%% (lunge)", math.floor(ctx.contact.stretch * 100 + 0.5)),
      string.format("wobble x%.2f", tm), "bad")
  end
  local inc = (ctx.incoming and Data.incomingMul[ctx.incoming]) or 1
  if inc ~= 1 then
    factor("Returning a " .. Data.types[ctx.incoming].name:lower(), string.format("wobble x%.2f", inc), "bad")
  end
  local defence = ctx.incoming == "smash" and ctx.traits and ctx.traits.defence
  if defence then
    inc = inc * defence
    factor("Defence specialist", string.format("wobble x%.2f", defence), "good")
  end
  -- (the run into the shot doesn't make it shakier: a stable lunge at the end is what counts,
  -- and being stretched is already its own factor)

  local from = ctx.from
  local dx, dy = target.x - from.x, target.y - from.y
  local dist = math.sqrt(dx * dx + dy * dy)
  local ux, uy = dx / dist, dy / dist
  local netS = -from.y / uy
  local h0 = ctx.h0

  local name = def.name
  local cross = false
  if not def.serve and isSided(from) then
    cross = (from.x > 0) ~= (target.x > 0)
    name = (cross and "Cross " or "Straight ") .. def.name:lower()
  end
  local crossMul = cross and tq("cross", lvl) or 1
  if cross then factor("Cross-court", string.format("wobble x%.2f", crossMul), "bad") end

  -- Rushed (fast incoming shot, slow reaction): no room to go cross, no time to swing.
  local rush = def.serve and 0 or Shots.rush(ctx.prep)
  local R = Data.rush
  local rushMul = 1
  if cross and rush > 0 and R.cross[shotId] then
    rushMul = 1 + rush * R.cross[shotId]
    factor(string.format("Rushed cross (%.2f s to prepare)", ctx.prep), string.format("wobble x%.2f", rushMul), "bad")
  end
  local powerMul = 1 - rush * (R.power[shotId] or 0)
  if powerMul < 0.999 then
    factor("Rushed: no time to swing", string.format("power x%.2f", powerMul), "bad")
  end

  -- Late (stretched): only straight and defensive shots are easy.
  local late = not def.serve and ctx.contact.state == "stretched"
  local lateMul = 1
  local lateReason
  if late and shotId == "smash" then
    lateReason = "Too late or rushed to smash"
  elseif late and cross then
    lateMul = tq("lateCross", lvl)          -- near-impossible without a good technique
    factor("Late cross shot", string.format("wobble x%.2f", lateMul), "bad")
  end

  local hrMul = ctx.hrMul or 1
  if hrMul > 1.005 then
    factor(string.format("Heart rate %d bpm", math.floor((ctx.hr or 0) + 0.5)), string.format("wobble x%.2f", hrMul), "bad")
  end
  local serveMul = def.serve and Data.serveEase or 1
  if def.serve then factor("Serve (own toss)", string.format("wobble x%.2f", serveMul), "good") end
  local mul = tech * tm * inc * crossMul * rushMul * lateMul * serveMul * hrMul

  -- net-clearance shots float higher over the tape with a weak technique
  local spec = def.spec
  if spec.kind == "net" then
    spec = { kind = "net", clearance = spec.clearance * tq("tightness", lvl) }
  end
  local bw = Data.baseWobble
  local wobble = { angle = bw.angle * mul, dir = bw.dir * mul, speed = bw.speed * mul, speedRange = Data.speedRange }

  local base = { shotId = shotId, def = def, name = name, cross = cross, factors = factors,
                 wobble = wobble, wobbleMul = mul, distance = dist }
  local function unavailable(reason)
    base.available = false
    base.reason = reason
    base.success = 0
    return base
  end

  if lateReason then return unavailable(lateReason) end
  if def.minContact and h0 < def.minContact then
    return unavailable(string.format("Too low to smash (contact %.1f m)", h0))
  end

  local maxV = ctx.maxSpeed * powerMul
  local sol
  if def.power then
    -- Hit at a set speed (smash: full power; drive: a share of it). A hard shot flies almost
    -- straight, so it can't land short: like a real player he keeps the pace and aims deeper
    -- (the same line, landing further back) until it passes the tape with power.clearance to
    -- spare (hand shake rarely puts it in the net). Searched in Data.powerDepth.step m steps
    -- from the asked depth, then bisected (a deeper landing always passes higher). Only if no
    -- landing up to power.maxY is safe at that pace does he slow down; with no margin
    -- anywhere, the fastest that clears at all.
    local SD, P = Data.powerDepth, def.power
    local clearance = P.clearance * (P.tight and tq("tightness", lvl) or 1)
    local top = maxV * P.share
    local sgn = target.y < 0 and -1 or 1
    local y0 = math.abs(target.y)
    local yMax = math.max(y0, P.maxY)
    local function try(y, v)
      local tg = y == y0 and target or { x = target.x, y = sgn * y }
      local ddx, ddy = tg.x - from.x, tg.y - from.y
      local dd = math.sqrt(ddx * ddx + ddy * ddy)
      local ns = -from.y / (ddy / dd)
      local s = Traj.solve(h0, dd, ns, { kind = "speed", speed = v })
      local room = s and s.clears and (s.netH or 0) - Traj.config.netHeight or nil
      return room, { sol = s, v = v, tg = tg, dist = dd, ux = ddx / dd, uy = ddy / dd, netS = ns }
    end
    local best
    for pass = 1, 2 do
      local margin = pass == 1 and clearance or 0
      local v = top
      while v >= P.minSpeed and not best do
        -- step back from the asked depth to the first safe landing, then bisect the last step
        local prev, y = nil, y0
        while true do
          local room, p = try(y, v)
          if room and room >= margin then
            if not prev then
              best = p
            else
              local lo, hi = prev, y
              while hi - lo > SD.tol do
                local m = (lo + hi) / 2
                local r = try(m, v)
                if r and r >= margin then hi = m else lo = m end
              end
              best = select(2, try(hi, v))
            end
            break
          end
          if y >= yMax - 1e-9 then break end
          prev, y = y, math.min(yMax, y + SD.step)
        end
        v = v - SD.speedStep
      end
      if best then break end
    end
    if not best then return unavailable(string.format("Can't %s over the net from here", def.name:lower())) end
    sol = best.sol
    if best.tg ~= target then
      target, dist, ux, uy, netS = best.tg, best.dist, best.ux, best.uy, best.netS
      base.distance = dist
      factor("Aimed deeper", string.format("lands %.1f m deep", math.abs(target.y)), nil)
    end
    local v = best.v
    factor(string.format("Power Lv%d", stats.power),
      v < top - 1e-6 and string.format("%d of %d m/s (net)", v, math.floor(top + 0.5)) or string.format("%d m/s", math.floor(v + 0.5)), nil)
  else
    sol = Traj.solve(h0, dist, netS, spec)
    if def.shortens and spec.kind == "apex" and (not sol or not sol.clears or sol.speed > maxV + 1e-6) then
      -- From close to the net a lift has to go up steeply to get over the tape, and then it
      -- can't reach the back (Data.shortLift): he lifts higher and the landing comes shorter,
      -- the deepest that clears the tape with room and that his power allows.
      local SL = Data.shortLift
      local sgn = target.y < 0 and -1 or 1
      local best
      local y = math.abs(target.y) - SL.step
      while y >= SL.minY - 1e-9 and not best do
        local tg = { x = target.x, y = sgn * y }
        local ddx, ddy = tg.x - from.x, tg.y - from.y
        local dd = math.sqrt(ddx * ddx + ddy * ddy)
        local ns = -from.y / (ddy / dd)
        local apex = spec.apex
        while apex <= SL.maxApex + 1e-9 do
          local s = Traj.solve(h0, dd, ns, { kind = "apex", apex = apex })
          if s and s.clears and (s.netH or 0) - Traj.config.netHeight >= SL.clearance and s.speed <= maxV + 1e-6 then
            best = { sol = s, tg = tg, dist = dd, ux = ddx / dd, uy = ddy / dd, netS = ns, apex = apex }
            break
          end
          apex = apex + SL.apexStep
        end
        y = y - SL.step
      end
      if best then
        sol, target, dist, ux, uy, netS = best.sol, best.tg, best.dist, best.ux, best.uy, best.netS
        spec = { kind = "apex", apex = best.apex }
        base.distance = dist
        factor("Too close to the net to lift deep", string.format("lands %.1f m deep", math.abs(target.y)), "bad")
      end
    end
    if not sol then return unavailable("No way to play this from here") end
    if not sol.clears then return unavailable("Can't clear the net from here") end
    if sol.speed > maxV + 1e-6 then
      return unavailable(string.format("Needs %.0f m/s, Power Lv%d gives %d", sol.speed, stats.power, maxV))
    end
  end

  local r = SM.evaluate(from, h0, target, spec, wobble, nil,
    { solution = sol, court = ctx.court, keepLandings = true })

  local rec = Traj.fly(h0, sol.speed * math.cos(sol.angle), sol.speed * math.sin(sol.angle), netS, { record = true })

  base.available = true
  base.success = r.success
  base.pNet, base.pLong, base.pWide, base.pShort = r.pNet, r.pLong, r.pWide, r.pShort
  base.solution = sol
  base.flight = sol.time
  base.overNet = (sol.netH or 0) - Traj.config.netHeight
  base.speed = sol.speed
  base.landings = r.landings
  base.classify = r.classify
  base.dir = { x = ux, y = uy }
  base.target = target           -- where it is aimed (a smash from far out lands deeper than asked)
  base.path = Shots.worldPath(from, ux, uy, rec.points)
  return base
end

---------------------------------------------------------------------------- the real hit

local function normal(rng)
  local u1, u2 = math.max(1e-12, rng()), rng()
  return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

-- Fly one real shot with a fresh random wobble.
-- Returns { outcome = "in"|"net"|"long"|"wide"|"short", landing, time, path, dt }
function Shots.execute(ctx, ev, rng)
  local sol, w = ev.solution, ev.wobble
  local angle = sol.angle + normal(rng) * w.angle
  local speed = sol.speed * SM.speedFactor(normal(rng), w)
  local phi = normal(rng) * w.dir
  local c, s = math.cos(phi), math.sin(phi)
  local wx, wy = ev.dir.x * c - ev.dir.y * s, ev.dir.x * s + ev.dir.y * c
  local from = ctx.from
  local netS = -from.y / wy
  local r = Traj.fly(ctx.h0, speed * math.cos(angle), speed * math.sin(angle), netS,
    { record = true, stopAtNet = true })
  local path = Shots.worldPath(from, wx, wy, r.points)
  local res = { path = path, dt = Traj.config.dt, time = r.time }
  if r.hitNet then
    local last = path[#path]
    res.landing = { x = last.x, y = last.y }
    -- it came down before reaching the net: a wild mishit off to the side is out, not net
    res.outcome = r.netH and "net" or SM.shortOfNet(from.x, wx, netS, r.land)
    res.ownSide = not r.netH        -- landed on the hitter's side of the net
    return res
  end
  res.landing = { x = from.x + wx * r.land, y = from.y + wy * r.land }
  res.outcome = ev.classify(res.landing.x, res.landing.y)
  return res
end

---------------------------------------------------------------------------- low serve

-- Where a server standing at `pos` (side +1 near / -1 far) tosses from and meets the shuttle.
-- Start: at the chest, a little in front (toward the net is -side in y). Contact is on the
-- racket head swung low on the right: `angle` puts the head centre at the contact height
-- (Body.angleForHead). Returns { start = {x,y,h}, contact = {x,y,h}, angle }.
function Shots.serveGeometry(pos, side)
  local T = Data.serveToss
  return {
    start = { x = pos.x, y = pos.y - side * T.startFront, h = T.startH },
    contact = { x = pos.x + side * T.contactRight, y = pos.y, h = Data.serveHeight },
    angle = Body.angleForHead(Data.serveHeight),
  }
end

-- Shuttle during the toss, u = 0 (leaves the chest) .. 1 (contact): a small arc under
-- gravity that lands on the contact point exactly at u = 1, on the way down.
function Shots.tossAt(g, u)
  local T = Data.serveToss.time
  local a, b, t = g.start, g.contact, u * T
  return { pos = { x = lerp(a.x, b.x, u), y = lerp(a.y, b.y, u) },
           h = lerp(a.h, b.h, u) + 0.5 * 9.81 * t * (T - t) }
end

-- Point on a recorded path where the falling shuttle comes down to height h.
-- Returns ground point, time, actual height.
function Shots.contactOnPath(path, dt, h)
  local peak = 1
  for i = 2, #path do if path[i].h > path[peak].h then peak = i end end
  for i = math.max(2, peak), #path do
    if path[i].h <= h then
      local a, b = path[i - 1], path[i]
      local f = (a.h - h) / math.max(1e-6, a.h - b.h)
      f = math.max(0, math.min(1, f))
      return { x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f }, (i - 2 + f) * dt, h
    end
  end
  local last = path[#path]
  return { x = last.x, y = last.y }, (#path - 1) * dt, last.h
end

-- Where the falling shuttle passes down through height h, or nil when the flight never
-- gets that high (after its peak). Returns ground point, time.
function Shots.descendThrough(path, dt, h)
  local peak = 1
  for i = 2, #path do if path[i].h > path[peak].h then peak = i end end
  if path[peak].h < h then return nil end
  for i = peak + 1, #path do
    if path[i].h <= h then
      local a, b = path[i - 1], path[i]
      local f = (a.h - h) / math.max(1e-6, a.h - b.h)
      return { x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f }, (i - 2 + f) * dt
    end
  end
  return nil
end

return Shots
