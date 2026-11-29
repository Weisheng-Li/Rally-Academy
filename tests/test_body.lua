-- Body/racket numbers vs the numbers the rules use.
local Body = require("src.core.body")
local ShotData = require("src.data.shots")

return {
  ["racket is 0.75 m, about half the 1.75 m player"] = function(t)
    t:near(Body.HEIGHT, 1.75, 1e-9, "height")
    t:near(Body.RACKET_LENGTH, 0.75, 1e-9, "racket length")
    t:near(Body.RACKET_LENGTH / Body.HEIGHT, 0.43, 0.02, "racket / height")
  end,

  ["max reach = shoulder + raised hand + racket at its top angle, about a real 1.75 m player's"] = function(t)
    t:near(Body.MAX_REACH, Body.SHOULDER_HEIGHT + Body.ARM_UP + Body.RACKET_LENGTH * math.sin(math.rad(Body.TOP_ANGLE)),
      1e-9, "max reach")
    t:ok(Body.MAX_REACH > 2.7 and Body.MAX_REACH < 2.9, string.format("max reach %.2f m", Body.MAX_REACH))
    t:ok(Body.ARM_UP <= Body.ARM_LENGTH, "the hand rises no more than a whole arm")
    t:ok(Body.SHOULDER_HEIGHT < Body.HEIGHT, "shoulder below the top of the head")
  end,

  ["every contact height in the shot data is within reach"] = function(t)
    for depth, row in pairs(ShotData.contactHeight) do
      for timing, h in pairs(row) do
        t:ok(h <= Body.MAX_REACH + 1e-9,
          string.format("%s/%s contact %.2f m is above max reach %.2f m", depth, timing, h, Body.MAX_REACH))
      end
    end
  end,

  ["every shot's minimum contact height is reachable on time"] = function(t)
    for id, def in pairs(ShotData.types) do
      if def.minContact then
        t:ok(def.minContact <= ShotData.contactHeight.back.ontime,
          string.format("%s needs %.2f m but on-time back contact is %.2f m", id, def.minContact,
            ShotData.contactHeight.back.ontime))
      end
    end
  end,

  ["racket angle points at the shuttle height"] = function(t)
    t:near(math.deg(Body.racketAngle(Body.MAX_REACH)), Body.TOP_ANGLE, 1e-6, "highest contact = top angle, hand up")
    t:near(math.deg(Body.racketAngle(Body.SHOULDER_HEIGHT)), 0, 1e-6, "shoulder height = level")
    t:near(math.deg(Body.racketAngle(Body.MIN_REACH)), -90, 1e-6, "lowest = straight down")
    t:ok(select(1, Body.grip(Body.RACKET_TOP - 0.01)) == 0, "hand stays at the shoulder below the racket's top")
    t:near(select(1, Body.grip(Body.MAX_REACH)), Body.ARM_UP, 1e-9, "hand fully up at max reach")
    for h = Body.MIN_REACH, Body.MAX_REACH, 0.1 do
      local lift, a = Body.grip(h)
      local tipH = Body.SHOULDER_HEIGHT + lift + math.sin(a) * Body.RACKET_LENGTH
      t:near(tipH, h, 1e-6, string.format("tip height for h=%.2f", h))
    end
  end,

  ["real racket head (0.22 m) is wider than the real shuttle (0.065 m)"] = function(t)
    t:ok(Body.RACKET_HEAD_WIDTH > Body.SHUTTLE_DIAMETER, "head narrower than shuttle")
    t:ok(Body.RACKET_HEAD < Body.RACKET_LENGTH, "head longer than the racket")
  end,

  ["hitting spot is left of and behind the shuttle for both sides"] = function(t)
    -- near player faces -y (left = -x, behind = +y); far player faces +y (left = +x, behind = -y)
    local near = Body.hittingSpot({ x = 0, y = 3 }, 1)
    t:ok(near.x < 0 and near.y > 3, "near player spot should be at -x, +y")
    local far = Body.hittingSpot({ x = 0, y = -3 }, -1)
    t:ok(far.x > 0 and far.y < -3, "far player spot should be at +x, -y")
  end,
}
