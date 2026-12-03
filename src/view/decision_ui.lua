-- The frozen-at-contact UI: pick a target area (a ring on the court with its success %),
-- then, if shots land too close to tell apart (a smash just short of a clear: one ring with a
-- range), pick the flight by clicking its drawn path, then pick a recovery spot inside the
-- reachable area. Hovering shows the breakdown tooltip, landing spread and flight path.
local Layout = require("src.config.layout")
local Draw = require("src.view.draw")
local Assets = require("src.view.assets")
local Court = require("src.core.court")
local Groups = require("src.view.target_groups")

local DecisionUI = {}
DecisionUI.__index = DecisionUI

local C = Layout.colors
local T = Layout.targets

function DecisionUI.new(cam)
  local self = setmetatable({}, DecisionUI)
  self.cam = cam
  self.mode = "target"     -- "target" | "flight" | "recovery"
  self.hover = nil         -- option index under the mouse (path, tooltip)
  self.hoverGroup = nil    -- target mode: ring under the mouse
  self.group = nil         -- flight / recovery: the ring that was clicked
  self.selected = nil      -- recovery: the option picked
  self.mouse = { x = 0, y = 0 }
  self.decisionRef = nil
  return self
end

function DecisionUI:reset()
  self.mode, self.hover, self.hoverGroup, self.group, self.selected = "target", nil, nil, nil, nil
end

-- Rings of this decision (cached per options table).
function DecisionUI:_groups(options)
  if options ~= self._groupsOf then
    self._groupsOf = options
    self._groupList, self._byOption = Groups.build(options, T.mergeDist)
    self._lift = nil
  end
  return self._groupList, self._byOption
end

local function bubbleW(g) return #Groups.label(g) > 4 and T.rangeW or T.bubbleW end

-- Screen geometry for a ring and its floating bubble.
local function rawGeom(cam, g)
  local gx, gy, s = cam:project(g.pos.x, g.pos.y, 0)
  local bx, by = cam:project(g.pos.x, g.pos.y, T.bubbleHeight)
  bx = bx + (g.pos.x >= 0 and 1 or -1) * T.bubbleOffsetX
  local w = bubbleW(g)
  return { gx = gx, gy = gy, s = s, bx = math.floor(bx - w / 2), by = math.floor(by - T.bubbleH / 2), px = bx, w = w }
end

-- Bubbles that would still overlap (rings close but not merged) are lifted apart: the one
-- further up the screen goes up until there is T.bubbleGap px between them.
local function spread(cam, groups)
  local list = {}
  for _, g in ipairs(groups) do list[#list + 1] = { g = g, r = rawGeom(cam, g) } end
  table.sort(list, function(a, b) return a.r.by > b.r.by end)   -- lowest on screen first
  local lift = {}
  for i, a in ipairs(list) do
    lift[a.g] = 0
    for j = 1, i - 1 do
      local b = list[j]
      local bTop = b.r.by - lift[b.g]
      if math.abs(a.r.px - b.r.px) < (a.r.w + b.r.w) / 2 + T.bubbleGap and a.r.by - lift[a.g] > bTop - T.bubbleH - T.bubbleGap then
        lift[a.g] = a.r.by - (bTop - T.bubbleH - T.bubbleGap)
      end
    end
  end
  return lift
end

function DecisionUI:geom(g, groups)
  if not self._lift then self._lift = spread(self.cam, groups) end
  local r = rawGeom(self.cam, g)
  r.by = r.by - (self._lift[g] or 0)
  r.py = r.by + T.bubbleH / 2
  return r
end

local function ringRadius(g) return T.ringRadius + g.spread end

-- Ring (or its bubble) under the mouse; overlapping rings go to the nearest centre.
function DecisionUI:_hitGroup(rally, mx, my)
  local groups = self:_groups(rally.decision.options)
  local best, bestD
  for gi, g in ipairs(groups) do
    local r = self:geom(g, groups)
    if mx >= r.bx and mx <= r.bx + r.w and my >= r.by and my <= r.by + T.bubbleH then return gi end
    local R = ringRadius(g)
    local rx, ry = R * r.s * 1.3, R * r.s * 0.6
    local dx, dy = (mx - r.gx) / rx, (my - r.gy) / ry
    local d = dx * dx + dy * dy
    if d <= 1 and (not bestD or d < bestD) then best, bestD = gi, d end
  end
  return best
end

-- Flight step: the playable shot of the chosen ring whose drawn path passes nearest the mouse.
function DecisionUI:_hitFlight(rally, mx, my)
  local options = rally.decision.options
  local best, bestD
  for _, i in ipairs(self.group.playable) do
    local path = options[i].eval.path
    for k = 1, #path, 2 do
      local x, y = self.cam:project(path[k].x, path[k].y, path[k].h)
      local d = (x - mx) ^ 2 + (y - my) ^ 2
      if not bestD or d < bestD then best, bestD = i, d end
    end
  end
  -- a % bubble is the surest pick: straight shots' paths start in the same screen column
  for i, l in pairs(self:_flightLabels(options)) do
    if mx >= l.x and mx <= l.x + T.bubbleW and my >= l.y and my <= l.y + T.bubbleH then return i end
  end
  if bestD and bestD <= T.flightPick ^ 2 then return best end
  return nil
end

-- Where each flight's % bubble sits: along its path (T.flightLabelAt of the way); bubbles that
-- would overlap are pushed apart, the higher one up.
function DecisionUI:_flightLabels(options)
  local list = {}
  for _, i in ipairs(self.group.playable) do
    local path = options[i].eval.path
    local p = path[math.max(1, math.floor(#path * T.flightLabelAt))]
    local x, y = self.cam:project(p.x, p.y, p.h)
    list[#list + 1] = { i = i, x = math.floor(x - T.bubbleW / 2), y = math.floor(y - T.bubbleH - 3) }
  end
  table.sort(list, function(a, b) return a.y > b.y end)
  local out = {}
  for k, a in ipairs(list) do
    for j = 1, k - 1 do
      local b = list[j]
      if math.abs(a.x - b.x) < T.bubbleW + T.bubbleGap and a.y > b.y - T.bubbleH - T.bubbleGap then
        a.y = b.y - T.bubbleH - T.bubbleGap
      end
    end
    out[a.i] = a
  end
  return out
end

function DecisionUI:_recoverySpot(rally, option)
  local d = rally.decision
  local g = self.cam:unproject(self.mouse.x, self.mouse.y)
  if not g then return Court.basePos(rally.players[d.hitterKey].side) end
  return rally:clampRecovery(option, g)
end

function DecisionUI:update(rally, mx, my, forced)
  if rally.decision ~= self.decisionRef then
    self.decisionRef = rally.decision
    self:reset()
  end
  self.mouse.x, self.mouse.y = mx, my
  local groups, byOption = self:_groups(rally.decision.options)
  if self.mode == "target" then
    self.hoverGroup = self:_hitGroup(rally, mx, my)
    if forced and forced.hover and byOption[forced.hover] then
      for gi, g in ipairs(groups) do if g == byOption[forced.hover] then self.hoverGroup = gi end end
    end
    local g = groups[self.hoverGroup or 0]
    self.hover = g and #g.members == 1 and g.members[1] or nil
  elseif self.mode == "flight" then
    self.hover = self:_hitFlight(rally, mx, my)
    if forced and forced.hover and self._byOption[forced.hover] == self.group then self.hover = forced.hover end
  end
end

function DecisionUI:_pick(i)
  self.selected, self.mode = i, "recovery"
end

function DecisionUI:_back()
  if self.mode == "recovery" and self.group and #self.group.playable > 1 then
    self.mode, self.selected = "flight", nil
  else
    self.mode, self.selected, self.group = "target", nil, nil
  end
end

function DecisionUI:mousepressed(rally, x, y, button)
  if button == 2 then
    if self.mode ~= "target" then self:_back() end
    return
  end
  if button ~= 1 then return end
  if self.mode == "target" then
    local groups = self:_groups(rally.decision.options)
    local g = groups[self:_hitGroup(rally, x, y) or 0]
    if not g or #g.playable == 0 then return end
    self.group = g
    if #g.playable == 1 then self:_pick(g.playable[1]) else self.mode = "flight" end
  elseif self.mode == "flight" then
    local i = self:_hitFlight(rally, x, y)
    if i then self:_pick(i) end
  else
    local o = rally.decision.options[self.selected]
    rally:commit(self.selected, self:_recoverySpot(rally, o))
  end
end

function DecisionUI:keypressed(rally, key)
  if self.mode == "recovery" and key == "space" then
    local hitter = rally.players[rally.decision.hitterKey]
    rally:commit(self.selected, Court.basePos(hitter.side))
  elseif key == "escape" and self.mode ~= "target" then
    self:_back()
  end
end

-- Force UI state from dev flags (screenshots): --pick K opens the flight step when K shares
-- its ring with another shot, else the recovery step.
function DecisionUI:force(rally, forced)
  local options = rally.decision.options
  if forced.pick and options[forced.pick] and not options[forced.pick].disabled then
    local _, byOption = self:_groups(options)
    self.group = byOption[forced.pick]
    if #self.group.playable > 1 and not forced.recovery then
      self.mode = "flight"
    else
      self:_pick(forced.pick)
    end
  end
end

---------------------------------------------------------------------------- drawing

local function drawRing(cam, pos, r, filled)
  local pts = cam:groundCircle(pos.x, pos.y, r, 24)
  if filled then love.graphics.polygon("fill", pts) end
  love.graphics.polygon("line", pts)
end

-- Path color = how long the shuttle takes to land: fast (hard) shots one color,
-- slow (floaty) shots the other, blended in between. No reading of the opponent.
function DecisionUI.flightColor(t)
  local fc = Layout.flightColors
  local u = math.max(0, math.min(1, (t - fc.fastTime) / (fc.slowTime - fc.fastTime)))
  local a, b = fc.fast, fc.mid
  if u > 0.5 then a, b, u = fc.mid, fc.slow, u - 0.5 end
  u = u * 2
  return { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u }
end

function DecisionUI:_drawPath(o, alpha)
  local path = o.eval.path
  if not path then return end
  Draw.color(DecisionUI.flightColor(o.eval.flight), alpha or 0.95)
  for i = 2, #path - 1, 2 do
    local p = path[i]
    local x, y = self.cam:project(p.x, p.y, p.h)
    love.graphics.rectangle("fill", math.floor(x), math.floor(y), 2, 2)
  end
end

function DecisionUI:_drawLandings(o)
  local l = o.eval.landings
  if not l then return end
  Draw.color(Draw.successColor(o.eval.success), 0.7)
  for i = 1, #l, 6 do
    local x, y = self.cam:project(l[i].x, l[i].y, 0)
    love.graphics.rectangle("fill", math.floor(x), math.floor(y), 1, 1)
  end
end

-- Reachable recovery area (a circle on the ground), clipped to own half.
function DecisionUI:_drawRecoveryArea(rally, o, strong)
  local d = rally.decision
  local hitter = rally.players[d.hitterKey]
  local cam = self.cam
  local c = hitter.pos
  -- skewed circle: shorter against the hitter's momentum (braking comes first)
  local pts = {}
  for i = 0, 47 do
    local ang = i / 48 * math.pi * 2
    local dx, dy = math.cos(ang), math.sin(ang)
    local r = math.max(0.05, hitter:recoveryRadius(dx, dy, o.recoverTime, o.recoverPause, o.follow))
    local x, y = cam:project(c.x + dx * r, c.y + dy * r, 0)
    pts[#pts + 1] = x; pts[#pts + 1] = y
  end
  love.graphics.stencil(function()
    local a = Court.HALF_WIDTH_SINGLES
    local y1, y2 = hitter.side * 0.4, hitter.side * (Court.LENGTH + 0.3)
    local p = {}
    for _, q in ipairs({ { -a, y1 }, { a, y1 }, { a, y2 }, { -a, y2 } }) do
      local x, y = cam:project(q[1], q[2], 0)
      p[#p + 1] = x; p[#p + 1] = y
    end
    love.graphics.polygon("fill", p)
  end, "replace", 1)
  love.graphics.setStencilTest("greater", 0)
  Draw.color(C.recovery, strong and 0.18 or 0.08)
  local ok = pcall(love.graphics.polygon, "fill", pts)
  if not ok then love.graphics.polygon("line", pts) end
  Draw.color(C.recovery, strong and 0.9 or 0.5)
  Draw.dashed(pts, true)
  love.graphics.setStencilTest()
end

local function groupColor(g) return g.hi and Draw.successColor(g.hi) or C.disabled end

-- Ground layer: drawn under athletes.
function DecisionUI:drawGround(rally)
  local d = rally.decision
  local groups = self:_groups(d.options)
  for gi, g in ipairs(groups) do
    local active = (gi == self.hoverGroup and self.mode == "target") or g == self.group
    Draw.color(groupColor(g), active and 0.35 or 0.12)
    drawRing(self.cam, g.pos, ringRadius(g), true)
  end

  local o = d.options[self.selected or self.hover or 0]
  if o and not o.disabled then
    self:_drawRecoveryArea(rally, o, self.mode == "recovery")
    self:_drawLandings(o)
  end
end

local CONTACT_LABEL = { early = "EARLY", ontime = nil, stretched = "STRETCHED" }

local function drawBubble(x, y, w, label, col, active, dim)
  Draw.color(C.panel, dim and 0.4 or 0.95)
  love.graphics.rectangle("fill", x, y, w, T.bubbleH, 3, 3)
  Draw.color(col, dim and 0.3 or 1)
  love.graphics.setLineWidth(active and 2 or 1)
  love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, T.bubbleH - 1, 3, 3)
  love.graphics.setLineWidth(1)
  if not dim then Draw.text(label, x, y + 1, col, Assets.fonts.normal, "center", w) end
end

-- Overlay layer: bubbles, paths, tooltip.
function DecisionUI:drawOverlay(rally)
  local d = rally.decision
  local cam = self.cam
  local groups = self:_groups(d.options)

  if self.mode == "flight" then
    -- every playable flight of the chosen ring, each with its own %: click the one you want
    for _, i in ipairs(self.group.playable) do
      if i ~= self.hover then self:_drawPath(d.options[i], 0.4) end
    end
    if self.hover then self:_drawPath(d.options[self.hover]) end
  else
    local focus = d.options[self.selected or self.hover or 0]
    if focus and not focus.disabled then
      self:_drawPath(focus)
    elseif self.mode == "target" and groups[self.hoverGroup or 0] then
      for _, i in ipairs(groups[self.hoverGroup].playable) do self:_drawPath(d.options[i], 0.6) end
    end
  end

  for gi, g in ipairs(groups) do
    if self.mode == "flight" and g == self.group then goto continue end   -- its flights carry the %s
    local r = self:geom(g, groups)
    local col = groupColor(g)
    local active = (gi == self.hoverGroup and self.mode == "target") or g == self.group
    local dim = self.mode ~= "target" and g ~= self.group
    Draw.color(col, dim and 0.3 or 0.9)
    love.graphics.line(r.gx, r.gy, r.px, r.by + T.bubbleH)
    local label = Groups.label(g)
    if self.mode == "recovery" and g == self.group and #g.playable > 1 then
      label = string.format("%d%%", math.floor(d.options[self.selected].eval.success * 100 + 0.5))
    end
    drawBubble(r.bx, r.by, r.w, label, col, active, dim)
    ::continue::
  end

  if self.mode == "flight" then
    for i, l in pairs(self:_flightLabels(d.options)) do
      local o = d.options[i]
      local x, y = l.x, l.y
      local col = Draw.successColor(o.eval.success)
      drawBubble(x, y, T.bubbleW, string.format("%d%%", math.floor(o.eval.success * 100 + 0.5)), col, i == self.hover, false)
    end
  end

  local hitter = rally.players[d.hitterKey]
  if self.mode == "recovery" then
    local o = d.options[self.selected]
    local spot = self:_recoverySpot(rally, o)
    local fx, fy = cam:project(hitter.pos.x, hitter.pos.y, 0)
    local sx, sy = cam:project(spot.x, spot.y, 0)
    Draw.color(C.recovery, 0.9)
    Draw.dashed({ fx, fy, sx, sy }, false)
    local CourtView = require("src.view.court_view")
    CourtView.drawAthlete(cam, { pos = spot, side = hitter.side }, C.recovery, 0.45)
    Draw.color(C.recovery)
    love.graphics.line(sx - 3, sy - 3, sx + 3, sy + 3)
    love.graphics.line(sx - 3, sy + 3, sx + 3, sy - 3)
  end

  -- contact badge over the hitter
  local ct = d.contact
  local label = CONTACT_LABEL[ct.state]
  local x, y = cam:project(hitter.pos.x, hitter.pos.y, require("src.core.body").MAX_REACH + 0.4)
  if label then
    if ct.state == "stretched" then label = string.format("%s %d%%", label, math.floor(ct.stretch * 100 + 0.5)) end
    Draw.text(label, x - 50, y, ct.state == "early" and C.good or C.bad, Assets.fonts.normal, "center", 100)
    y = y - 11
  end

  local hovered = self.mode ~= "recovery" and self.hover and d.options[self.hover]
  if hovered then self:_drawTooltip(rally, hovered) end
end

function DecisionUI:_drawTooltip(rally, o)
  local tt = Layout.tooltip
  local font = Assets.fonts.normal
  local ev = o.eval
  local lines = {}
  local function add(l, r, col) lines[#lines + 1] = { l = l, r = r, col = col } end
  local function pct(p) return string.format("%d%%", math.floor(p * 100 + 0.5)) end

  add(ev.name .. " > " .. o.label, nil, C.text)
  for _, f in ipairs(ev.factors) do
    local col = f.effect == "good" and C.good or (f.effect == "bad" and C.bad or C.textDim)
    add(f.label, f.value, col)
  end
  add("-", nil)
  if o.disabled then
    add(o.disabled, nil, C.bad)
  else
    local risk = string.format("Net %s  Long %s  Wide %s", pct(ev.pNet), pct(ev.pLong), pct(ev.pWide))
    if (ev.pShort or 0) > 0 then risk = risk .. "  Short " .. pct(ev.pShort) end
    add(risk, nil, C.textDim)
    add("Success", pct(ev.success), Draw.successColor(ev.success))
    add(string.format("Flight %.2fs  %.1fm", ev.flight, ev.distance),
      string.format("Over net %+.2fm", ev.overNet), C.textDim)
    add(string.format("Recovery pause %.2fs", o.recoverPause),
      string.format("then %.2fs", math.max(0, o.recoverTime - o.recoverPause)), C.textDim)

    -- no opponent reach / momentum here: reading the opponent is the player's job
  end

  local w = tt.width
  local h = tt.padding * 2 + #lines * tt.lineH
  local x = (o.pos.x < 0) and tt.rightX or tt.leftX
  local y = tt.y

  Draw.panel(x, y, w, h)
  for i, ln in ipairs(lines) do
    local ly = y + tt.padding + (i - 1) * tt.lineH
    if ln.l == "-" then
      Draw.color(C.textDim, 0.6)
      love.graphics.line(x + tt.padding, ly + tt.lineH / 2, x + w - tt.padding, ly + tt.lineH / 2)
    else
      Draw.text(ln.l, x + tt.padding, ly, ln.col, font)
      if ln.r then Draw.text(ln.r, x + tt.padding, ly, ln.col, font, "right", w - tt.padding * 2) end
    end
  end
end

return DecisionUI
