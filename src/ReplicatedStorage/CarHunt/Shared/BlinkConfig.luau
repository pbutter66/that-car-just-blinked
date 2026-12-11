-- Phase 1 tuning shared by the server and every client: how each species gives itself away,
-- how it runs when found, and how the lot decides which cars are awake. Clue timing comes from
-- a hash of server time, so every player sees the same car move at the same moment.
local Config = {}

-- clue:  one species clue per `every` seconds, lasting `lasts`. `shy` cars only do it while
--        nobody stands within that many studs. Rows A and B tell 1.5x less often than in the
--        first build (spotting was too easy); Row C is unchanged.
-- blink: the universal tell. Living cars close their headlamps for a moment now and then.
-- chase: speeds in studs/s; `time` is how long the chase lasts before the car escapes.
Config.Species = {
    ["Wagback"] = {
        wakeWeight = 1,
        clue = {every = 7, lasts = 0.9},
        blink = {every = 12},
        chase = {brain = "zigzag", cruise = 12.5, sprint = 15, weave = 1.4, time = 10},
    },
    ["Sneaker Sedan"] = {
        wakeWeight = 1,
        clue = {every = 8, lasts = 0.9},
        blink = {every = 13},
        chase = {brain = "sprinter", cruise = 19, sprint = 19, stamina = 3.2, rest = 1.6, tired = 3,
            jukeRange = 7, jukeWidth = 3.2, jukeGap = 0.9, tripWindow = 2.5, trip = 1.2, time = 11},
    },
    ["Yawn Van"] = {
        wakeWeight = 2,
        clue = {every = 9, lasts = 1.1, shy = 18},
        blink = {every = 14},
        chase = {brain = "dozer", cruise = 18.5, sprint = 18.5, doze = 2.2, wakeRange = 17,
            yawnEvery = 3.6, yawn = 1.1, time = 11},
    },
    ["Cone Crab"] = {
        wakeWeight = 1,
        clue = {every = 10.5, lasts = 0.9},
        blink = {every = 15},
        -- escape: after scuttling out of its stall it bolts this long, and cannot be caught
        -- until then (a touch shoves you aside).
        chase = {brain = "crab", cruise = 10, sprint = 18.5, coneEvery = 2.2, coneLife = 4,
            cornered = 2.6, dash = 19, aisleShift = -1.5, escape = 0.6, time = 11},
    },
    ["Stretch Limo"] = {
        -- wakeWeight is per stall, and Row C has three limo stalls and three bus stalls. A simulation
        -- of the director (two cars awake, one waking whenever one sleeps) gives the bus's share of
        -- wakes: limo 4 against the bus's 1, about 30%; limo 2, about 40%; limo 1 would be 50%.
        -- Buses stay a little rarer than limos, which matches their bigger reward. Raise this to make
        -- buses rarer again.
        wakeWeight = 2,
        clue = {every = 7, lasts = 1.1, shy = 18},
        blink = {every = 11},
        -- Faster than you on the straights, slow round corners, backs up slowly from the lane's
        -- ends. Only its trunk side counts: the hook must be thrown from behind the rear third,
        -- and its nose shoves you aside if you run into it.
        chase = {brain = "limo", cruise = 19, corner = 10, reverse = 8, endPause = 1.6, time = 12},
    },
    ["Busipede"] = {
        wakeWeight = 1,
        clue = {every = 8, lasts = 1.0},
        blink = {every = 12},
        -- Faster than you, but halts for `dwell` seconds at each painted bus stop, and can only be
        -- hooked while it stands still (plus Config.Reel.busGrace after it pulls away). Stops are lot x positions on the A-B and B-C aisles, and a
        -- lot z position on the west side. None on the B-C aisle: the finder starts there.
        chase = {brain = "bus", cruise = 22, corner = 12, reverse = 9, endPause = 1.2, dwell = 0.8, time = 12,
            stops = {AB = {-24, 21}, west = {-41.5}, BC = {}}},
    },
}
-- The practice car outside each garage stays awake and shows its clue often.
Config.Practice = {every = 2.0, lasts = 0.8, blinkEvery = 4.5}
Config.Blink = {lasts = 0.32}
-- A wrong honk jams the horn, sets off the car's alarm, spooks living cars nearby into holding
-- still, and resets the identification streak that multiplies catch coins.
-- lateGrace: a honk at a car whose life moved on less than this long ago is forgiven (no jam,
-- no alarm, streak kept): the player saw it move and was simply a moment late.
Config.Honk = {jam = 3, alarm = 2.5, spookRadius = 22, spookTime = 10, streakStep = 0.1, streakCap = 5,
    lateGrace = 8}
-- Awake cars per row: half the players, rounded up, from minPerRow to maxPerRow.
-- (Dec 2026 pace pass: clues and blinks come about a third sooner, two cars per row are awake
-- even when you play alone, and a caught car's life moves on within 3-7 seconds.)
-- holdRange / maxHold: a living car due to fall asleep stays awake while a player is within
-- holdRange studs of it, for up to maxHold seconds longer, so its life does not jump away
-- from someone who is walking up to it.
Config.Director = {wakeDelay = {3, 7}, liveFor = {90, 150}, relocate = {2, 5}, minPerRow = 2, maxPerRow = 3,
    holdRange = 42, maxHold = 45}
-- Harmless movements with a visible cause, somewhere on the lot every few seconds.
-- restAfterSleep: no scene at a car whose life left it this recently.
-- blame: a wrong honk this soon after a scene names the cause (bird, cart, wind).
-- twitch: the share of cart and bird scenes that also set off the bumped car's own clue once
-- (its wiper, tap, shutter...), and gustTwitch the share of a row's cars a gust does it to.
-- flicker / gustFlicker: the same for the headlamps. The jolt makes them go dark for one blink
-- (Config.Blink.lasts), exactly like a living car's blink. Added Dec 2026: the stud-style neon
-- headlamps made blinks readable from across the lot, so a blink alone had become proof.
-- Living or not: a moving part or a dark lamp never proves a car is alive. What made it happen?
Config.Ambient = {every = {5, 9}, kinds = {gust = 1, cart = 2, bird = 2}, nearRow = 45, dormantBias = 0.8,
    restAfterSleep = 10, blame = 8, twitch = 0.6, gustTwitch = 0.25, flicker = 0.45, gustFlicker = 0.2}
-- A living car never starts a tell (clue or blink) while you look straight at it: its middle
-- within `radius` of the centre of your screen (a share of the screen's shorter side) and `range`
-- studs. You catch it from the corner of your eye. The practice car ignores this.
Config.Stare = {radius = 0.2, range = 140}
-- Arrival camera, in studs from your head. The default zoom (12.5) put the view inside the
-- garage, under the door housing. arrivalZoom keeps it just inside the garage mouth with the
-- practice car in view. Once you walk walkOutDistance studs out of the garage it eases to
-- walkOutZoom over walkOutEase seconds, unless you changed the zoom yourself. arrivalWindow is how
-- long (in rendered seconds, from the first frame that knows about the arrival) the client keeps
-- trying to set that view while the avatar and garage finish loading.
Config.Camera = {arrivalZoom = 7, walkOutZoom = 12.5, walkOutDistance = 12, walkOutEase = 0.8, arrivalWindow = 8}
-- burst: a honked car bolts at burstSpeed for its first `burst` seconds on the move.
-- grace: touches only count once the chase has run this long.
-- deadEndPenalty: how strongly a fleeing car avoids the aisles' dead-end east ends.
-- longBurst: the startle speed of the 21-stud Row C cars, while they pull out of the stall and
-- for longEscape seconds after; they cannot be caught until then. shoveCooldown: how often a
-- Row C car can shove the same finder aside when a touch does not count.
Config.Chase = {sprintRange = 16, burst = 1.2, burstSpeed = 24, grace = 0.35, deadEndPenalty = 16,
    longBurst = 24, longEscape = 0.6, shoveCooldown = 0.8}
-- Tow hook and reel (every public species and the practice car; a species with no profile below
-- would still be caught by touch). The Row C rules ride on the hook: the limo only takes it from
-- behind (the trunk side) and the bus only while it stands at a stop, or `busGrace` seconds after
-- it pulls away (the stop is short, and the hook is a button press). Cars longer than a Row A car
-- are hooked and landed by their nearer end (TowReel.trim).
-- range: how close you must get to throw the hook; cooldown between throws. Then hold to reel.
-- Held, the cable tension settles at holdLevel (grip: how fast); let go, it eases towards 0.
-- While it is held inside the car's green zone the car comes in by `rate` percent per second.
-- A surge (signalled by revving `warn` seconds ahead) pulls with `force` per second, and only
-- giveLine of that on a cable you have let go: hold through it and the cable snaps at `snap`.
-- Tapping keeps the tension under the green zone, so it barely reels. Below `slack` the car
-- drags itself back (slackDrag per second), and after slipAfter seconds of slack the hook
-- slips off. A surge also drags it back by surgeDrag while you let go. maxTime ends a reel that
-- goes nowhere. leeway: extra room the server allows for network delay. landAt: studs from
-- you when it is landed.
-- armAfter: the hook can only be thrown this long into the chase, once the car has bolted, so
-- there is always a short chase first.
-- reachSlack: extra studs the server allows past range, because a fleeing car and a running
-- player are each a little behind on the other side of the network.
Config.Reel = {range = 15, reachSlack = 5, cooldown = 0.8, armAfter = 1.0, start = 25, holdLevel = 60, grip = 5, ease = 3, giveLine = 0.15,
    slack = 10, slackDrag = 8, surgeDrag = 4, snap = 100, slipAfter = 2.5, maxTime = 14, warn = 0.6,
    leeway = 4, landAt = 6, busGrace = 0.6,
    profiles = {
        -- The practice car teaches it: one gentle surge, and its cable cannot snap.
        Practice = {green = {30, 90}, rate = 50, first = {1.8, 2.0}, every = {3, 4}, surge = 0.5, force = 120,
            warn = 0.8, noSnap = true, slipAfter = 5},
        -- Gentle, regular tugs with a long warning.
        Wagback = {green = {50, 82}, rate = 54, first = {1.3, 1.8}, every = {3.0, 4.0}, surge = 0.8, force = 232,
            warn = 0.8},
        -- Short, sharp bursts, more often.
        ["Sneaker Sedan"] = {green = {52, 80}, rate = 54, first = {1.0, 1.4}, every = {2.4, 3.0}, surge = 0.5, force = 245},
        -- Rows B and C (Dec 2026), tuned with a simulation of the reel (TowReel itself, a player who
        -- lets go `react` seconds after the revving starts). Played well a Row A car lands in about
        -- 4 s, Row B in about 5 and Row C in 4.5-5, and holding through a surge always snaps. Row C
        -- is hard because of where the hook is allowed, not a long reel: its rates were raised
        -- (limo 42 to 52, bus 36 to 44) because whole chases ran 9-13 s. A bus rate of 48 or more
        -- lets a player who never lets go land it, so don't raise it that far.
        -- A snap needs a late let-go: warn plus 0.3-0.4 s, so about 1.1 s of delay for B and C (1.3 s
        -- for the van, 1.4 s for the Wagback). A person on a phone plus a slow connection is nearer
        -- 0.7-0.9 s: let go on the warning, then the press travels to the server. A first version of
        -- the crab snapped every time on 3G with a margin of 0.85 s, hence these.
        -- slackDrag, surgeDrag and armAfter (optional, per profile) override the Config.Reel defaults.
        -- armAfter is when the hook can first be thrown. A crab needs about 1.3 s to scuttle out and
        -- a 21-stud car about 1.9 s to bolt clear of its stall (measured from the chase start, see
        -- Brain.catchable), so those wait a little longer rather than refuse an early press.
        -- Heavy: one long, hard pull after a long warning, with long calm gaps to reel in.
        ["Yawn Van"] = {green = {46, 84}, rate = 38, first = {1.8, 2.3}, every = {3.0, 4.0}, surge = 1.0, force = 300,
            warn = 1.0, slipAfter = 4, surgeDrag = 2},
        -- Busy: short, frequent jerks, so you let go and grab again about twice per reel.
        ["Cone Crab"] = {green = {54, 80}, rate = 52, first = {1.5, 1.9}, every = {1.5, 2.2}, surge = 0.4, force = 255,
            warn = 0.75, armAfter = 1.5},
        -- Quick: sharp tugs close together, and each one costs you more line.
        ["Stretch Limo"] = {green = {52, 82}, rate = 52, first = {1.5, 1.9}, every = {1.8, 2.5}, surge = 0.6, force = 250,
            warn = 0.7, slackDrag = 12, armAfter = 2.0},
        -- Marathon: the slowest reel, with long surges.
        ["Busipede"] = {green = {50, 84}, rate = 44, first = {1.8, 2.3}, every = {2.8, 3.8}, surge = 1.1, force = 340,
            warn = 0.9, slipAfter = 3.5, slackDrag = 12, armAfter = 2.0},
    }}

-- Lag compensation (Dec 2026, tested with Studio's network simulator). On a slow connection the
-- server sees the player a little behind, and the player's screen shows the car a little behind,
-- where each really is: on 3G a touch that looked solid on screen was 5.7+ studs off on the server.
-- Measured on 3G (ping ~0.4 s): the server sees the player's position ~0.42 s late (0.36-0.51),
-- and the player's screen shows the car a further ~0.15 s late. So the server keeps the last
-- moments of each chasing car's positions and also checks touches and hook throws against where
-- the car was between `near` and `far` round trips ago (Player:GetNetworkPing), which covers what
-- that player saw, jitter included. maxPing caps how far back it looks (0.4 s ping: 0.32-0.74 s).
-- touch and reach add a little room on that rewound check (studs per second of ping). stop is how
-- long after a bus pulls away a touch still counts, in round trips.
Config.Lag = {maxPing = 0.4, near = 0.8, far = 1.6, touch = 2, reach = 4, stop = 1.6}

-- 32-bit integer hash (murmur3 finaliser). Pure integer maths, so every machine agrees.
local function mul32(a, b)
    local lo = bit32.band(a, 0xFFFF) * b
    local hi = bit32.band(bit32.rshift(a, 16) * b, 0xFFFF)
    return bit32.band(lo + hi * 65536, 0xFFFFFFFF)
end
function Config.hash(k, seed)
    local h = bit32.bxor(k % 4294967296, mul32(math.floor(seed * 1000) % 4294967296 + 1, 0x9E3779B9))
    h = bit32.bxor(h, bit32.rshift(h, 16))
    h = mul32(h, 0x85EBCA6B)
    h = bit32.bxor(h, bit32.rshift(h, 13))
    h = mul32(h, 0xC2B2AE35)
    h = bit32.bxor(h, bit32.rshift(h, 16))
    return h / 4294967296
end

-- One window per `every` seconds at a hashed spot in each period. Returns progress 0..1 through
-- the window, or nil outside it.
function Config.window(t, seed, every, lasts)
    local s = t + seed
    local k = math.floor(s / every)
    local start = k * every + Config.hash(k, seed) * (every - lasts)
    local f = (s - start) / lasts
    if f >= 0 and f < 1 then return f end
    return nil
end

-- Coin multiplier for the next catch after `streak` correct identifications in a row.
function Config.multiplier(streak)
    return 1 + Config.Honk.streakStep * math.clamp(streak, 0, Config.Honk.streakCap)
end

return Config