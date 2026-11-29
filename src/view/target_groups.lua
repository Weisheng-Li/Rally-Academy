-- Target options that land close together on the same side (a smash just short of a clear)
-- share one ring: you pick the area first, then the flight (src/view/decision_ui.lua).
-- Pure (no love.*), so tests can check it.
local G = {}

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- options: { pos = {x, y}, disabled, eval = { success } }. Two options join when they are on
-- the same side (x sign) and their targets are closer than `merge` m.
-- Returns groups (each { members = {option index...}, playable = {...}, pos = centre,
-- spread = farthest member from the centre (m), lo, hi = success range of the playable ones })
-- and byOption[i] = the group of option i.
function G.build(options, merge)
  local groups, byOption = {}, {}
  -- a shot that can't be played gets no ring (unless none can: then they show as "--")
  local any = false
  for _, o in ipairs(options) do if not o.disabled then any = true end end
  for i, o in ipairs(options) do
    if any and o.disabled then goto skip end
    local home
    for _, g in ipairs(groups) do
      for _, j in ipairs(g.members) do
        local p = options[j].pos
        if (p.x >= 0) == (o.pos.x >= 0) and dist(p, o.pos) < merge then home = g; break end
      end
      if home then break end
    end
    if home then home.members[#home.members + 1] = i
    else home = { members = { i } }; groups[#groups + 1] = home end
    byOption[i] = home
    ::skip::
  end
  for _, g in ipairs(groups) do
    local cx, cy = 0, 0
    for _, j in ipairs(g.members) do cx, cy = cx + options[j].pos.x, cy + options[j].pos.y end
    g.pos = { x = cx / #g.members, y = cy / #g.members }
    g.spread, g.playable = 0, {}
    for _, j in ipairs(g.members) do
      local o = options[j]
      g.spread = math.max(g.spread, dist(o.pos, g.pos))
      if not o.disabled then
        g.playable[#g.playable + 1] = j
        local s = o.eval.success
        g.lo, g.hi = math.min(g.lo or s, s), math.max(g.hi or s, s)
      end
    end
  end
  return groups, byOption
end

-- Bubble text: "96%", a range "89-96%" when the shots differ, "--" when none is playable.
function G.label(g)
  if not g.lo then return "--" end
  local lo, hi = math.floor(g.lo * 100 + 0.5), math.floor(g.hi * 100 + 0.5)
  if lo == hi then return string.format("%d%%", hi) end
  return string.format("%d-%d%%", lo, hi)
end

return G
