-- Developer command-line flags (used for automated screenshots and tuning runs).
--   --profile N                skip the title screen: you play at level N (1-6)
--   --opp N                    opponent level (1-6, default 3)
--   --seed N                   fixed random seed
--   --server near|far          who serves first (default near)
--   --auto N                   AI plays your first N shots, then you take over
--   --hover K                  force-hover target option K when deciding
--   --pick K                   force-select option K (the flight step if it shares a ring, else recovery)
--   --mouse X,Y                fake mouse position in virtual pixels
--   --shot SECONDS             save screenshots/shot.png after SECONDS and quit
--   --skidshot SECONDS         save it SECONDS into the first landed shuttle's skid instead
--   --demo NAME                open a prototype demo scene (src/scenes/demo_NAME.lua), e.g. balance
--   --clip N                   lunge demo: loop only clip N
--   --clock HH:MM              training demo: start at this time of day
--   --speed N                  training demo: time speed (1, 3, 10, 30)
--   --coach N                  training demo: click to coach every N seconds (at --mouse or the centre)
--   --anytime                  --shot fires at SECONDS even mid-rally (no decision needed)
--   --career N                 skip the title: a new career at league N (1-6), opens on the hub
--   --open NAME                with --career: drawer[:N picked slot] | athlete[:stat] | desk | bracket[:N won] | promotion;
--                              with --title: naming or naming:Name (the name dialog)
--   --room NAME                with --career: look into this room first (court | lobby | gym)
--   --plan A,B,C,D             with --career: start with these programs in slots 1-4 (- = empty)
--   --player K                 tournament: the comparison panel shows seed K (as if clicked)
--   --unlock                   with --career: every training program unlocked
--   --scene NAME               open a scene by name (src/scenes/NAME.lua), e.g. quickmatch
--   --title                    with --career: show the title screen (career running) instead
--   --autoplay                 career: tournaments play themselves (AI plays your matches at x3,
--                              screens move on by themselves); prints each step
--   --gif SECONDS              record screenshots/shot.gif from SECONDS in, then quit. While a gif
--                              is set the game runs on a fixed step (one frame per gif frame)
--   --giflen SECONDS           gif length (default 4)
--   --giffps N                 gif frames per second (default 20)
--   --gifscale N               gif pixel scale over the 640x360 canvas (default 2)
local Dev = {}

function Dev.parse(args)
  local d = {}
  local i = 1
  while i <= #args do
    local a, v = args[i], args[i + 1]
    if a == "--profile" then d.profile = tonumber(v) or 3; i = i + 1
    elseif a == "--opp" then d.opp = tonumber(v); i = i + 1
    elseif a == "--seed" then d.seed = tonumber(v); i = i + 1
    elseif a == "--server" then d.server = v; i = i + 1
    elseif a == "--demo" then d.demo = v; i = i + 1
    elseif a == "--zoom" then d.zoom = true
    elseif a == "--anytime" then d.anytime = true
    elseif a == "--clip" then d.clip = tonumber(v); i = i + 1
    elseif a == "--clock" then d.clock = v; i = i + 1
    elseif a == "--speed" then d.speed = tonumber(v); i = i + 1
    elseif a == "--coach" then d.coach = tonumber(v); i = i + 1
    elseif a == "--career" then d.career = tonumber(v) or 1; i = i + 1
    elseif a == "--open" then d.open = v; i = i + 1
    elseif a == "--room" then d.room = v; i = i + 1
    elseif a == "--player" then d.player = tonumber(v); i = i + 1
    elseif a == "--plan" then
      d.plan = {}
      for id in (v .. ","):gmatch("([^,]*),") do d.plan[#d.plan + 1] = id ~= "" and id ~= "-" and id or false end
      i = i + 1
    elseif a == "--title" then d.title = true
    elseif a == "--scene" then d.scene = v; i = i + 1
    elseif a == "--unlock" then d.unlock = true
    elseif a == "--autoplay" then d.autoplay = true; d.autoDecisions = math.huge
    elseif a == "--gif" then d.gifAt = tonumber(v); i = i + 1
    elseif a == "--giflen" then d.gifLen = tonumber(v); i = i + 1
    elseif a == "--giffps" then d.gifFps = tonumber(v); i = i + 1
    elseif a == "--gifscale" then d.gifScale = tonumber(v); i = i + 1
    elseif a == "--auto" then d.autoDecisions = tonumber(v); i = i + 1
    elseif a == "--hover" then d.hover = tonumber(v); i = i + 1
    elseif a == "--pick" then d.pick = tonumber(v); i = i + 1
    elseif a == "--shot" then d.shotAt = tonumber(v); i = i + 1
    elseif a == "--skidshot" then d.skidShot = tonumber(v); d.shotAt = d.shotAt or 0; i = i + 1
    elseif a == "--mouse" then
      local x, y = v:match("([%d%.]+),([%d%.]+)")
      d.mouse = { x = tonumber(x), y = tonumber(y) }
      i = i + 1
    end
    i = i + 1
  end
  return d
end

return Dev
