-- Shot data for the physics shot model. Placeholder balance numbers.
-- spec kinds (see src/core/trajectory.lua):
--   apex  = peak height (m)     net = height over the tape (m)     speed = launch speed (m/s)
-- smash and drive (power = {...}) are hit at a set pace and aimed deeper until they clear the tape.
return {
  types = {
    clear       = { name = "Clear",       skill = "clear", spec = { kind = "apex", apex = 5.5 } },
    smash       = { name = "Smash",       skill = "smash", spec = { kind = "speed" }, minContact = 1.9,
                    power = { share = 1.0, clearance = 0.15, maxY = 5.9, minSpeed = 25 } },
    drop        = { name = "Drop",        skill = "drop",  spec = { kind = "net", clearance = 0.25 } },
    push_clear  = { name = "Push clear",  skill = "drive", spec = { kind = "apex", apex = 3.5 } },
    drive       = { name = "Drive",       skill = "drive", spec = { kind = "speed" },
                    power = { share = 0.5, clearance = 0.25, tight = true, maxY = 6.3, minSpeed = 8 } },
    block       = { name = "Block",       skill = "drop",  spec = { kind = "net", clearance = 0.20 } },
    lift        = { name = "Lift",        skill = "lift",  spec = { kind = "apex", apex = 4.5 }, shortens = true },
    push        = { name = "Push",        skill = "drive", spec = { kind = "net", clearance = 0.35 } },   -- unused for now (tape-height push; tools/bench)
    flat_lift   = { name = "Flat lift",   skill = "lift",  spec = { kind = "speed" },
                    power = { share = 0.5, clearance = 0.25, tight = true, maxY = 6.3, minSpeed = 18 } },
    net         = { name = "Net shot",    skill = "net",   spec = { kind = "net", clearance = 0.12 } },
    net_kill    = { name = "Net kill",    skill = "net",   spec = { kind = "speed" },
                    power = { share = 0.55, clearance = 0.03, maxY = 4.5, minSpeed = 20 } },
    short_serve = { name = "Short serve", skill = "net",   spec = { kind = "net", clearance = 0.15 }, serve = true },
    long_serve  = { name = "High serve",  skill = "lift",  spec = { kind = "apex", apex = 6.0 }, serve = true },
  },

  -- [contact height band][target depth] -> shot type. The band comes from how high he meets
  -- the shuttle (bands, m), not from where on the court he is: a high ball in mid-court is
  -- a smash, a low one at the back a lift.
  matrix = {
    overhead = { back = "clear",      mid = "smash", front = "drop" },
    middle   = { back = "push_clear", mid = "drive", front = "block" },
    low      = { back = "lift",       mid = "flat_lift", front = "net" },
  },
  bands = { overhead = 1.6, low = 1.1 },   -- overhead at or above, low below; middle between
  -- Upgrades: { [matrix shot] = { shot, skill, level } }: once his technique for `skill` reaches
  -- `level`, `shot` replaces the matrix shot (unless he is stretched). None for now: a default
  -- punch clear lost points in the sim (intercepted in mid-court; it is a deception shot).
  upgrades = {},
  -- Net kill: met within `within` m of the net and at least `above` m over the tape, the front
  -- target is a kill (fast and down; only if one fits physically, see types.net_kill.power).
  netKill = { within = 1.0, above = 0.05 },

  -- Contact height (m) by depth: early / on time / fully stretched (interpolated by stretch).
  contactHeight = {
    back  = { early = 2.8, ontime = 2.6, stretched = 1.7 },   -- must stay <= Body.MAX_REACH (2.80 m), see tests
    mid   = { early = 1.6, ontime = 1.3, stretched = 0.8 },
    front = { early = 1.0, ontime = 0.6, stretched = 0.3 },
  },
  serveHeight = 1.0,         -- contact height of the low serve (rules: below 1.15 m)
  -- Low serve: the shuttle is held at the chest (startH high, startFront m in front of the
  -- body, so the near player's body hides it and the far player's doesn't), tossed in a
  -- small arc to the contact point (contactRight m of court to the player's right,
  -- serveHeight high) and hit on the way down, `time` s later (the arc bulges g*time^2/8
  -- above the straight line: 0.5 s -> 0.31 m). Nobody moves until contact.
  -- Court metres: sprites are squashed by the camera's heightScale (0.45), so contactRight
  -- 0.29 is where the drawn racket head reaches (tests/test_figure.lua checks).
  serveToss = { time = 0.5, contactRight = 0.29, startH = 1.2, startFront = 0.15 },

  -- Hand shake (1 sigma) for a Lv5 technique, on-time contact.
  baseWobble = { angle = math.rad(1.6), dir = math.rad(2.2), speed = 0.06 },
  -- However shaky the hand, a shot leaves the racket at this share of its intended speed at
  -- most / least (a wild mishit is slow or a bit hot, never 20x faster). Without it a
  -- very shaky shot could launch at hundreds of m/s and break the flight integrator.
  speedRange = { 0.5, 1.6 },
  -- Technique level of the shot's family (1-10) -> curves (linear between listed levels).
  technique = {
    -- The ladder: the athlete tiers sit at technique 1 / 2 / 3 / 6 / 8 / 10 (src/data/athletes.lua)
    -- and every curve below is listed at those levels. Mean success over a set of common rally
    -- shots (on time, stretched, cross, blocking a smash): Backyard ~35%, Beginner ~50%,
    -- Intermediate ~67%, Advanced ~82%, National ~90%, Elite ~96%.
    -- hand shake x baseWobble
    wobble = { [1] = 4.0, [2] = 2.5, [3] = 1.55, [6] = 0.9, [8] = 0.7, [10] = 0.5 },
    -- wobble x at a full stretch (late): a good technique copes with being late
    late = { [1] = 2.0, [2] = 1.7, [3] = 1.51, [6] = 1.33, [8] = 1.24, [10] = 1.15 },
    -- cross-court shots are harder with a weak technique
    cross = { [1] = 1.33, [2] = 1.19, [3] = 1.13, [6] = 1.08, [8] = 1.05, [10] = 1.03 },
    -- late (or red momentum) AND cross: extra x on top; near-impossible without a good technique
    lateCross = { [1] = 3.25, [2] = 2.7, [3] = 2.1, [6] = 1.53, [8] = 1.37, [10] = 1.2 },
    -- net-clearance shots (drop, net, block, drive, push, short serve): clearance x
    -- (beginners float them high over the tape)
    tightness = { [1] = 1.8, [2] = 1.2, [3] = 0.97, [6] = 0.91, [8] = 0.88, [10] = 0.85 },
    -- highest contact (m) from the overhead technique (mean of clear, drop, smash): beginners
    -- have no overhead, so they let it drop and hit flat or upward (and can't smash, minContact)
    contactCeiling = { [1] = 1.5, [2] = 2.2, [3] = 2.48, [6] = 2.67, [8] = 2.73, [10] = 2.8 },
  },
  timingMul = { early = 0.85, ontime = 1.0 },   -- stretched: technique.late
  -- serves: your own toss, no movement, no incoming shot -> much steadier than a rally shot
  -- (x technique wobble: Lv1 lands ~90% of short serves, Lv2 ~98%, Lv3 and up ~100%)
  serveEase = 0.35,
  incomingMul = { smash = 1.25, drive = 1.10 },     -- returning fast shots is harder
  -- Rushed: little time between reading the shot and meeting it (prep = flight to the contact
  -- minus his reaction). No room to turn the racket for a cross shot (cross: extra wobble x(1 +
  -- rush * k)) and no time to swing (power: share of max speed lost). rush is 0 at `calm` s of
  -- prep or more, 1 at `full` s or less. Rules: tests/test_smash_rules.lua (rushed defence).
  rush = {
    calm = 0.60, full = 0.15,
    cross = { block = 2.4, net = 2.4, drop = 2.4, drive = 1.8, flat_lift = 1.8, push_clear = 1.8,
              lift = 60, clear = 60 },
    power = { lift = 0.15, clear = 0.15, flat_lift = 0.15, drive = 0.15, push_clear = 0.15 },
  },

  lowestContact = 0.2,       -- m: a shot meets where it passes him (smash defence) no lower than this
  earlySlack = 0.30,         -- arrive this many seconds before the shuttle = early
  highContactStep = 0.1,     -- m: early, he takes it at the highest of these steps he can reach in time
  -- A lift too close to the net to reach the back (types[..].shortens): landings `step` m
  -- shorter (down to minY m past the net), peaks from the usual apex up to maxApex in
  -- apexStep m steps; the deepest that passes the tape by `clearance` m within his power.
  shortLift = { step = 0.3, minY = 1.8, maxApex = 10, apexStep = 0.75, clearance = 0.10 },
  -- Shots hit at a set pace (types[..].power: share of max speed, clearance over the tape
  -- (tight: scaled by technique like net shots), maxY = deepest landing (smash: just inside the
  -- far doubles long service line), minSpeed). Too steep to clear: aimed deeper in `step` m
  -- steps then to `tol` m; nothing safe up to maxY: slowed in `speedStep` m/s steps.
  powerDepth = { step = 0.4, tol = 0.05, speedStep = 2.0 },

  skillNames = { clear = "Clear", smash = "Smash", drop = "Drop", net = "Net", drive = "Drive", lift = "Lift" },
}
