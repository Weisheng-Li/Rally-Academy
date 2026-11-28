-- Career: one athlete from Backyard to World Champion. Pure Lua (no love.*).
-- Holds the training sim (src/core/training.lua) running his days, the 4-slot daily plan,
-- his league, the tournament he is in (src/core/tournament.lua) and his history.
--
--   c = Career.new({ rng, name, level, plan })   plan: program ids per slot (default: empty)
--   Career.setSlot(c, i, programId | false)   change a slot that hasn't started yet
--   Career.slotLocked(c, i)                   started or done today
--   Career.athleteDef(c)                      him as a match athlete (src/core/athlete.lua def)
--   Career.enter(c) -> tournament;  Career.finish(c) -> { promoted, from, to, champion }
local CD = require("src.data.career")
local Athletes = require("src.data.athletes")
local Training = require("src.core.training")
local Tournament = require("src.core.tournament")
local Progress = require("src.data.progress")

local Career = {}
Career.data = CD

local PROGRAMS = {}
for _, p in ipairs(CD.programs) do PROGRAMS[p.id] = p end
function Career.program(id) return id and PROGRAMS[id] or nil end

local IDLE = { kind = "idle", label = "Free time" }   -- no loc: he stays wherever he is

-- Fill a schedule block from a program (or free time) in place, so the sim's current block
-- table stays the same object.
local function fill(block, programId)
  local p = Career.program(programId) or IDLE
  block.kind, block.loc, block.label, block.focus, block.program = p.kind, p.loc, p.label, p.focus, p.id
end

-- Warm-up and cool-down only happen on a day with something planned: with an empty plan the
-- whole day is free time.
local function frame(c)
  local any = false
  for i = 1, #c.slots do if c.plan[i] then any = true end end
  for _, b in ipairs(c.schedule) do
    if b.base and b.base.kind ~= "free" then
      local p = any and b.base or IDLE
      b.kind, b.loc, b.label = p.kind, p.loc, p.label
    end
  end
end

-- Stats the sim's shot model uses for the untrained ones (placeholders, src/data/career.lua).
local function statsHook(c)
  return function(st)
    for _, k in ipairs(CD.movement.fromLegs) do st[k] = st.legs end
    for _, k in ipairs(CD.movement.fromLeague) do st[k] = Athletes.levels[c.level].stats[k] end
  end
end

function Career.new(o)
  o = o or {}
  local c = { name = o.name or "You", level = o.level or CD.startLevel, history = {}, plan = {},
              rng = o.rng or math.random, champion = false }
  for i, id in ipairs(o.plan or CD.defaultPlan) do c.plan[i] = id end
  local defs, slotIndex = {}, {}
  for i, b in ipairs(CD.day) do
    defs[i] = { start = b.start, stop = b.stop, kind = b.kind or "idle", loc = b.loc, label = b.label }
    if b.slot then slotIndex[b.slot] = i end
  end
  local schedule = Training.buildSchedule(defs)
  c.schedule, c.slots = schedule, {}
  for i, b in ipairs(CD.day) do
    if not b.slot then schedule[i].base = { kind = b.kind, loc = b.loc, label = b.label } end
  end
  for slot, i in pairs(slotIndex) do
    c.slots[slot] = schedule[i]
    schedule[i].slot = slot
    fill(schedule[i], c.plan[slot])
  end
  frame(c)
  -- every trainable stat starts at the league's level (Backyard = 1)
  local start = {}
  local L = Athletes.levels[c.level].stats
  for _, group in pairs(Training.data.skills) do
    for _, k in ipairs(group) do start[k] = math.floor(L[k]) end
  end
  c.sim = Training.new({ rng = c.rng, schedule = schedule, start = start, statsHook = statsHook(c),
                        arriveAt = CD.arriveAt })
  return c
end

function Career.slotBlock(c, i) return c.slots[i] end

-- A slot is locked once its block has started today (running or done).
function Career.slotLocked(c, i)
  return c.sim.clock >= c.slots[i].start
end

-- Sessions he has done of a program (see Training: T.sessionSets sets in one block).
function Career.sessions(c, id) return c.sim.sessions[id] or 0 end

-- Has he done enough of the programs this one needs (src/data/career.lua needs)?
function Career.unlocked(c, id)
  local p = PROGRAMS[id]
  if not p then return false end
  for req, n in pairs(p.needs or {}) do
    if Career.sessions(c, req) < n then return false end
  end
  return true
end

-- What a locked program still waits for: { { id, label, have, need } } in a fixed order.
function Career.missing(c, id)
  local out = {}
  for req, n in pairs(PROGRAMS[id].needs or {}) do
    local have = Career.sessions(c, req)
    if have < n then out[#out + 1] = { id = req, label = PROGRAMS[req].label, have = have, need = n } end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Debug: every program open (sessions topped up to what everything needs).
function Career.unlockAll(c)
  for _, p in ipairs(CD.programs) do
    for req, n in pairs(p.needs or {}) do c.sim.sessions[req] = math.max(Career.sessions(c, req), n) end
  end
end

function Career.setSlot(c, i, id)
  if Career.slotLocked(c, i) then return false end
  if id and not (PROGRAMS[id] and Career.unlocked(c, id)) then return false end
  c.plan[i] = id or false
  fill(c.slots[i], c.plan[i])
  frame(c)
  return true
end

-- The first slot that hasn't started and has nothing in it (where the next picked program
-- goes), or nil when every open slot is filled.
function Career.nextEmptySlot(c)
  for i = 1, #c.slots do
    if not c.plan[i] and not Career.slotLocked(c, i) then return i end
  end
  return nil
end

-- Swap two slots' programs; both must be open.
function Career.swapSlots(c, i, j)
  if Career.slotLocked(c, i) or Career.slotLocked(c, j) then return false end
  c.plan[i], c.plan[j] = c.plan[j], c.plan[i]
  fill(c.slots[i], c.plan[i]); fill(c.slots[j], c.plan[j])
  frame(c)
  return true
end

-- Rough reps a day per stat from today's plan (the athlete page's "Lv2 in about a day").
-- Each block's working time (P.estimate.work of it) goes to its drill shots or gym
-- exercises evenly; drill reps also feed T.drill.physical, exercises their gains. Warm-up
-- (jogging) counts when it runs. Stat -> reps (progress units) per day.
function Career.dailyReps(c)
  local T, E = Training.data, Progress.estimate
  local out = {}
  local function add(k, v) out[k] = (out[k] or 0) + v end
  for _, b in ipairs(c.schedule) do
    local sec = (b.stop - b.start) / T.minutesPerSecond * E.work
    if b.kind == "drill" and b.focus and b.focus[1] == "footwork" then
      local reps = sec / E.footworkRep
      for stat, g in pairs(T.footwork.gains) do add(stat, reps * g) end
    elseif b.kind == "drill" and b.focus then
      local reps = sec / E.drillRep
      for _, shot in ipairs(b.focus) do add(shot, reps / #b.focus) end
      for stat, g in pairs(T.drill.physical) do add(stat, reps * g) end
    elseif b.kind == "gym" or b.kind == "warmup" then
      local list = b.kind == "warmup" and { "jog" } or b.focus or {}
      for _, ex in ipairs(list) do
        local X = T.exercises[ex]
        local reps = sec / #list / X.repTime
        for stat, g in pairs(X.gains) do add(stat, reps * g) end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------- checkpoints (debug rewind)
-- A deep copy that keeps shared tables shared (the sim's schedule blocks are the career's
-- slots, the running activity points at its block...). Functions are kept as they are.
local function deepCopy(v, memo)
  if type(v) ~= "table" then return v end
  if memo[v] then return memo[v] end
  local out = {}
  memo[v] = out
  for k, x in pairs(v) do out[deepCopy(k, memo)] = deepCopy(x, memo) end
  return setmetatable(out, getmetatable(v))
end

-- The whole career as it is now (taken every morning by the hub).
function Career.snapshot(c)
  local state = {}
  for k, v in pairs(c) do state[k] = v end
  return { state = deepCopy(state, {}), day = c.sim.day, clock = c.sim.clock }
end

-- Put the career back as it was at the snapshot, in place (c stays the same table, so the
-- sim's stats hook, which reads c, keeps working). The snapshot stays reusable.
function Career.restore(c, snap)
  local state = deepCopy(snap.state, {})
  for k in pairs(c) do c[k] = nil end
  for k, v in pairs(state) do c[k] = v end
end

-- Sim seconds since the snapshot was taken (huge on another day).
function Career.sinceSnapshot(c, snap)
  if c.sim.day ~= snap.day then return math.huge end
  return (c.sim.clock - snap.clock) / Training.data.minutesPerSecond
end

-- His stat levels as a match sees them.
function Career.stats(c)
  return Training.stats(c.sim)
end

function Career.rating(c) return Tournament.rating(Career.stats(c)) end

-- Typical stats of the next league (what the athlete card compares against).
function Career.targetStats(c)
  return Athletes.levels[math.min(#Athletes.levels, c.level + 1)].stats
end

function Career.athleteDef(c)
  local L = Athletes.levels[c.level]
  return { name = c.name, title = L.title, stats = Career.stats(c), brain = L.brain, level = c.level }
end

function Career.event(c) return CD.events[c.level] end

function Career.enter(c)
  c.tournament = Tournament.new({ level = c.level, you = Career.athleteDef(c), rng = c.rng })
  return c.tournament
end

-- After the tournament is over: record it, promote on a win.
function Career.finish(c)
  local t = c.tournament
  if not t or not t.over then return nil end
  local res = { from = c.level, to = c.level, promoted = false, champion = false }
  local result
  if t.won then
    result = "Won"
    if c.level < #Athletes.levels then
      c.level = c.level + 1
      res.promoted, res.to = true, c.level
    else
      c.champion, res.champion = true, true
    end
  else
    result = "Lost " .. Tournament.roundName(t.rounds, t.lostRound)
  end
  c.history[#c.history + 1] = { day = c.sim.day, event = t.name, level = t.level, result = result, won = t.won }
  c.tournament = nil
  return res
end

return Career
