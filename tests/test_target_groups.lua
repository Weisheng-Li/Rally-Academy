-- Targets that land close on one side share a ring (src/view/target_groups.lua).
local Groups = require("src.view.target_groups")

local function opt(x, y, success, disabled)
  return { pos = { x = x, y = y }, eval = { success = success }, disabled = disabled }
end

return {
  ["a smash just short of a clear shares its ring; other corners stay apart"] = function(t)
    local options = {
      opt(-1.85, -6.2, 0.96), opt(1.85, -6.2, 0.93),     -- clears
      opt(-1.85, -5.7, 0.89), opt(1.85, -5.6, 0.90),     -- smashes, aimed deep
      opt(-1.85, -1.5, 0.65), opt(1.85, -1.5, 0.61),     -- drops
    }
    local groups, by = Groups.build(options, 1.0)
    t:ok(#groups == 4, "4 rings, got " .. #groups)
    t:ok(by[1] == by[3] and by[2] == by[4], "clear + smash share a ring on each side")
    t:ok(by[1] ~= by[2], "left and right never merge")
    t:ok(by[5] ~= by[1] and by[5] ~= by[6], "the drops have their own rings")
    t:ok(Groups.label(by[1]) == "89-96%", "range label: " .. Groups.label(by[1]))
    t:ok(Groups.label(by[5]) == "65%", "single label: " .. Groups.label(by[5]))
    t:ok(by[1].pos.y < -5.7 and by[1].pos.y > -6.2, "ring centred between them")
    t:ok(by[1].spread > 0.2 and by[1].spread < 0.3, "ring grows to cover both")
  end,

  ["a shot that can't be played gets no ring (unless none can)"] = function(t)
    local options = { opt(-1.85, -6.2, 0.96), opt(-1.85, -3.6, 0, "Can't smash over the net"), opt(1.85, -3.6, 0, "x") }
    local groups, by = Groups.build(options, 1.0)
    t:ok(#groups == 1 and #by[1].members == 1, "only the playable shot has a ring")
    t:ok(by[2] == nil and by[3] == nil, "unplayable shots: no ring")
    t:ok(Groups.label(by[1]) == "96%", "label " .. Groups.label(by[1]))
    local none = Groups.build({ opt(0, -3, 0, "x") }, 1.0)
    t:ok(Groups.label(none[1]) == "--", "nothing playable")
  end,
}
