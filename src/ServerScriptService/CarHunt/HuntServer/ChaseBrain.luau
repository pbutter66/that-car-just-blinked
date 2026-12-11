-- Phase 1 chase personalities for the public Row A and Row B species. A revealed car first
-- leaves its stall straight out into the aisle on the side away from its finder, then runs the
-- lot's lane network in its own way:
--   zigzag   (Wagback)        slower than a player and weaves; just run it down
--   sprinter (Sneaker Sedan)  faster than a player but tires; jukes when you get close, and two
--                             jukes in quick succession trip it over
--   dozer    (Yawn Van)       dozes after the honk, then runs fast but stops to yawn
--   crab     (Cone Crab)      scuttles sideways along its own aisle dropping cones, gets
--                             cornered at the end, then dashes back: block it or catch it there
-- Row C's 21-stud cars run one long lane instead (see LONG below):
--   limo     (Stretch Limo)   faster than a player on the straights, slow round corners; the hook
--                             only takes from behind, and its nose shoves you aside
--   bus      (Busipede)       faster than a player, but halts at painted bus stops and can only
--                             be hooked while it stands still
-- The server pivots the car to the CFrame step() returns and checks contact as before.
local Debris = game:GetService("Debris")
local Brain = {}
local Config
local nodes, byKey, exitsByRow = {}, {}, {}
local props, groundY

-- Lane centres and node columns, measured with the asphalt centred at (-9, -19).
local AISLES = {N = 10, AB = -23.25, BC = -58.85}
local XS = {-62, -39, -24, -9, 6, 21, 36, 48}
local WEST, EAST = -62, 48
-- Row C's 21-stud cars cannot turn round in an aisle, so they get one long lane: a U from the
-- A-B aisle's east end, down the west side (clear of the Row B sign) and along the B-C aisle to
-- its east end (clear of the lamp posts). The east side has no room for a 21-stud car to turn
-- (sign and lamp posts), so at either end a car stops and backs up. Both axles stay on the
-- lane, so the tail follows the nose round the corners.
local LONG = {ab = -23.25, bc = -59.75, west = -64, east = 46}
local lane = {}

function Brain.setup(lot, config)
    Config = config
    local a = lot.Asphalt
    local sx, sz = a.Position.X + 9, a.Position.Z + 19
    groundY = a.Position.Y + a.Size.Y / 2
    for name, z in pairs(AISLES) do
        for _, x in ipairs(XS) do
            local n = {aisle = name, pos = Vector2.new(x + sx, z + sz), nbrs = {}}
            table.insert(nodes, n)
            byKey[name .. x] = n
        end
    end
    local function link(p, q)
        table.insert(p.nbrs, q)
        table.insert(q.nbrs, p)
    end
    for name in pairs(AISLES) do
        for i = 1, #XS - 1 do link(byKey[name .. XS[i]], byKey[name .. XS[i + 1]]) end
    end
    -- One connector down the west side joins the three aisles; the east ends are dead ends.
    link(byKey["N" .. WEST], byKey["AB" .. WEST])
    link(byKey["AB" .. WEST], byKey["BC" .. WEST])
    exitsByRow[1] = {"N", "AB"}
    exitsByRow[2] = {"AB", "BC"}
    Brain.west, Brain.east = WEST + sx, EAST + sx
    lane = {
        Vector2.new(LONG.east + sx, LONG.ab + sz), Vector2.new(LONG.west + sx, LONG.ab + sz),
        Vector2.new(LONG.west + sx, LONG.bc + sz), Vector2.new(LONG.east + sx, LONG.bc + sz),
    }
    lane.cum = {0}
    for i = 2, #lane do lane.cum[i] = lane.cum[i - 1] + (lane[i] - lane[i - 1]).Magnitude end
    lane.len = lane.cum[#lane]
    lane.sx, lane.sz = sx, sz
    -- Bus stops, as distances along the lane, from the lot positions in the config.
    lane.stops = {}
    local bus = config.Species["Busipede"]
    local stops = bus and bus.chase.stops or {}
    for _, x in ipairs(stops.AB or {}) do table.insert(lane.stops, LONG.east - x) end
    for _, z in ipairs(stops.west or {}) do table.insert(lane.stops, lane.cum[2] + (LONG.ab - z)) end
    for _, x in ipairs(stops.BC or {}) do table.insert(lane.stops, lane.cum[3] + (x - LONG.west)) end
    table.sort(lane.stops)
    props = lot:FindFirstChild("ChaseProps")
    if not props then
        props = Instance.new("Folder")
        props.Name = "ChaseProps"
        props.Parent = lot
    end
end

local function angleTo(from, to)
    return math.atan2(math.sin(to - from), math.cos(to - from))
end

-- Next node: as far from the finder as possible, not straight back, never toward a close finder.
local function choose(b, node, player)
    local best, bestScore
    for _, m in ipairs(node.nbrs) do
        local score = (m.pos - player).Magnitude + math.random() * 5
        if m == b.prev then score = score - 14 end
        -- A dead end is a trap with the finder behind: only go there if everything else is worse.
        if #m.nbrs == 1 then score = score - (Config.Chase.deadEndPenalty or 0) end
        local toP = player - node.pos
        if toP.Magnitude < 28 and toP.Magnitude > 0.1 and (m.pos - node.pos).Unit:Dot(toP.Unit) > 0.5 then
            score = score - 25
        end
        if not bestScore or score > bestScore then best, bestScore = m, score end
    end
    return best
end

local ORANGE, WHITE = Color3.fromRGB(244, 124, 50), Color3.fromRGB(248, 246, 240)
local function conePart(parent, size, cf, color, shape, solid)
    local p = Instance.new("Part")
    p.Size, p.CFrame, p.Color = size, cf, color
    p.Shape = shape or Enum.PartType.Block
    p.Material = Enum.Material.SmoothPlastic
    p.Anchored = true
    p.CanCollide, p.CanQuery, p.CanTouch = solid == true, false, false
    p.Parent = parent
    return p
end
local function dropCone(b, at)
    local m = Instance.new("Model")
    m.Name = "ChaseCone"
    local up = CFrame.Angles(0, 0, math.pi / 2)
    local base = CFrame.new(at.X, groundY, at.Y)
    conePart(m, Vector3.new(1.9, 0.22, 1.9), base * CFrame.new(0, 0.11, 0), ORANGE, nil, true)
    conePart(m, Vector3.new(0.8, 1.25, 1.25), base * CFrame.new(0, 0.6, 0) * up, ORANGE, Enum.PartType.Cylinder, true)
    conePart(m, Vector3.new(0.45, 0.98, 0.98), base * CFrame.new(0, 1.2, 0) * up, WHITE, Enum.PartType.Cylinder, true)
    conePart(m, Vector3.new(0.6, 0.66, 0.66), base * CFrame.new(0, 1.7, 0) * up, ORANGE, Enum.PartType.Cylinder, true)
    conePart(m, Vector3.new(0.36, 0.36, 0.36), base * CFrame.new(0, 2.05, 0), ORANGE, Enum.PartType.Ball, true)
    m.Parent = props
    Debris:AddItem(m, b.cfg.coneLife)
    table.insert(b.cones, m)
end

-- Point on a polyline `s` studs from its start; the first and last legs carry on straight.
local function along(poly, cum, s)
    if s <= 0 then
        return poly[1] + (poly[2] - poly[1]).Unit * s
    end
    for i = 2, #poly do
        if s <= cum[i] or i == #poly then
            local a, b = poly[i - 1], poly[i]
            return a + (b - a).Unit * (s - cum[i - 1])
        end
    end
end

-- A painted bus stop: a yellow box where the bus will stand, with BUS STOP written in it.
local STOP_YELLOW = Color3.fromRGB(255, 212, 64)
local function stopMarker(at, yaw, strong)
    local m = Instance.new("Model")
    m.Name = "BusStopMarker"
    local cf = CFrame.new(at.X, groundY + 0.06, at.Y) * CFrame.Angles(0, yaw, 0)
    local alpha = strong and 0.1 or 0.55
    local w, l = 11, 23
    for _, e in ipairs({{0, l / 2, w, 0.5}, {0, -l / 2, w, 0.5}, {w / 2, 0, 0.5, l}, {-w / 2, 0, 0.5, l}}) do
        local p = conePart(m, Vector3.new(e[3], 0.08, e[4]), cf * CFrame.new(e[1], 0, e[2]), STOP_YELLOW)
        p.Material, p.Transparency, p.CastShadow = Enum.Material.Neon, alpha, false
    end
    local label = conePart(m, Vector3.new(9, 0.08, 3.2), cf * CFrame.Angles(0, math.pi / 2, 0), STOP_YELLOW)
    label.Transparency, label.CastShadow = 1, false
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Top
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 40
    gui.LightInfluence = 0
    local text = Instance.new("TextLabel")
    text.Size = UDim2.fromScale(1, 1)
    text.BackgroundTransparency = 1
    text.Text = "BUS STOP"
    text.TextScaled = true
    text.Font = Enum.Font.GothamBlack
    text.TextColor3 = STOP_YELLOW
    text.TextTransparency = alpha
    text.Parent = gui
    gui.Parent = label
    m.Parent = props
    return m
end

local function startLong(car, playerPos, t, cfg)
    local home = car.home.Position
    local corner = Vector2.new(home.X, LONG.bc + lane.sz)
    -- Pull forward into the B-C aisle and turn away from the finder, but never into a short run
    -- to the aisle's east end.
    local dirX = home.X >= playerPos.X and 1 or -1
    if dirX > 0 and (LONG.east + lane.sx) - (home.X + 12) < 30 then dirX = -1 end
    local exit = {Vector2.new(home.X, home.Z), corner, corner + Vector2.new(dirX * 12, 0)}
    exit.cum = {0, (corner - exit[1]).Magnitude}
    exit.cum[3] = exit.cum[2] + 12
    local size = car.model.Body.Size
    car.brain = {
        cfg = cfg, kind = cfg.brain, start = t, long = true,
        path = exit, cum = exit.cum, s = 0, dirS = 1, faceS = 1, onLane = false,
        -- It squeezes out of its stall at startle speed; only the lane's own corners slow it.
        laneDir = dirX, corners = {},
        half = size.Z * 0.375, y = home.Y, lift = car.model:GetAttribute("RevealLift") or 0.9,
        heading = car.model:GetAttribute("HeadingOffset") or 0, amount = 1, extra = 0, markers = {},
    }
    car.model:SetAttribute("CatchRule", cfg.brain == "bus" and "stop" or "trunk")
    return true
end

function Brain.start(car, playerPos, t)
    local exits = exitsByRow[car.tier]
    local spec = Config.Species[car.species]
    if spec and spec.chase and (spec.chase.brain == "limo" or spec.chase.brain == "bus") then
        return startLong(car, playerPos, t, spec.chase)
    end
    if not exits or not spec or not spec.chase or spec.chase.brain == "route" then return false end
    local cfg = spec.chase
    local home = car.home.Position
    -- Leave on the side away from the finder. A crab scuttles sideways with its claws out, which
    -- only fits in the wide A-B aisle (and 1.5 studs south of centre, clear of Row A's noses).
    local aisle = playerPos.Z > home.Z and exits[2] or exits[1]
    if cfg.brain == "crab" then aisle = "AB" end
    local exitNode, best = nil, math.huge
    for _, n in ipairs(nodes) do
        local d = math.abs(n.pos.X - home.X)
        if n.aisle == aisle and d < best then exitNode, best = n, d end
    end
    local shift = cfg.aisleShift or 0
    local size = car.model.Body.Size
    car.brain = {
        cfg = cfg, kind = cfg.brain, start = t,
        pos = Vector2.new(home.X, home.Z), y = home.Y, yaw = 0, yawGoal = 0, lat = 0, latGoal = 0,
        heading = car.model:GetAttribute("HeadingOffset") or 0,
        lift = car.model:GetAttribute("RevealLift") or 0.9,
        half = Vector2.new(size.X / 2, size.Z / 2),
        mode = cfg.brain == "dozer" and "doze" or "exit", untilT = t + (cfg.doze or 0),
        exitNode = exitNode, exitZ = exitNode.pos.Y + shift, dir = Vector2.new(0, exitNode.pos.Y > home.Z and 1 or -1),
        stamina = cfg.stamina or 0, nextJuke = 0, lastJuke = -math.huge, jukeAt = -math.huge,
        nextYawn = math.huge, nextCone = t + (cfg.coneEvery or 0), cones = {},
    }
    return true
end

-- The bus shows where it will stop: the stop it stands at, then the next two ahead of it.
local function refreshStops(b)
    local ahead = {}
    if b.onLane then
        for i = (b.dirS > 0 and 1 or #lane.stops), (b.dirS > 0 and #lane.stops or 1), b.dirS do
            local d = (lane.stops[i] - b.s) * b.dirS
            if d > 0.5 or (b.paused == "stop" and math.abs(d) < 0.01) then table.insert(ahead, lane.stops[i]) end
            if #ahead == 2 then break end
        end
    end
    local key = table.concat(ahead, ",")
    if key == b.markerKey then return end
    b.markerKey = key
    for _, m in ipairs(b.markers) do m:Destroy() end
    table.clear(b.markers)
    for i, s in ipairs(ahead) do
        local front = along(lane, lane.cum, s + b.half * b.faceS)
        local rear = along(lane, lane.cum, s - b.half * b.faceS)
        table.insert(b.markers, stopMarker((front + rear) / 2, math.atan2(front.X - rear.X, front.Y - rear.Y), i == 1))
    end
end

local function stepLong(car, b, t, dt)
    local cfg = b.cfg
    local stopped = false
    if b.paused then
        if t >= b.untilT then
            -- At an end of the lane it has to back out the way it came.
            if b.paused == "end" then b.dirS, b.lastStop = -b.dirS, nil end
            b.paused, b.unpausedAt = nil, t
        else
            stopped = true
        end
    end
    local backing = b.dirS ~= b.faceS
    local cornering = false
    for _, c in ipairs(b.corners) do
        if math.abs(b.s - c) < b.half + 1.5 then cornering = true end
    end
    local speed = backing and cfg.reverse or cfg.cruise
    -- Startled: it bolts out of its stall and keeps bolting for a moment out in the aisle.
    local escaping = not b.onLane or t < b.laneAt + Config.Chase.longEscape
    if escaping and not backing then speed = math.max(speed, Config.Chase.longBurst) end
    if cornering then speed = math.min(speed, cfg.corner) end
    if stopped then speed = 0 end
    local prev = b.s
    b.s = b.s + b.dirS * speed * dt
    if not b.onLane and b.s >= b.cum[#b.cum] then
        -- Out of the stall and straight in the aisle: carry on along the long lane.
        local at = along(b.path, b.cum, b.s)
        b.path, b.cum, b.onLane = lane, lane.cum, true
        b.s = lane.cum[3] + (at.X - (LONG.west + lane.sx))
        b.dirS, b.faceS = b.laneDir, b.laneDir
        b.corners = {lane.cum[2], lane.cum[3]}
        b.laneAt = t
        prev = b.s
    end
    b.free = b.onLane and t >= b.laneAt + Config.Chase.longEscape
    if b.onLane then
        if (b.s <= 0 or b.s >= lane.len) and not b.paused then
            b.s = math.clamp(b.s, 0, lane.len)
            b.paused, b.untilT = "end", t + cfg.endPause
            stopped = true
        end
        if b.kind == "bus" and not b.paused then
            for _, stop in ipairs(lane.stops) do
                if stop ~= b.lastStop and prev ~= b.s and (prev - stop) * (b.s - stop) <= 0 then
                    b.s, b.lastStop = stop, stop
                    b.paused, b.untilT = "stop", t + cfg.dwell
                    stopped = true
                    break
                end
            end
        end
        if b.kind == "bus" then refreshStops(b) end
    end
    if stopped then speed = 0 end
    local pose = stopped and "stop" or (backing and "backing" or "run")
    if b.kind == "limo" then
        -- It drives stretched out long and sleek, scrunches up to squeeze out of its stall and to
        -- get round corners, and shrinks a little to back up. The server's touch test uses the
        -- same length.
        local goal = stopped and 1 or ((cornering or not b.onLane) and 0.6 or (backing and 0.8 or 1.3))
        b.amount = b.amount + (goal - b.amount) * math.min(1, dt * 5)
        b.extra = 2.5 * b.amount
        local rounded = math.floor(b.amount * 20 + 0.5) / 20
        if rounded ~= car.model:GetAttribute("Stretch") then car.model:SetAttribute("Stretch", rounded) end
    end
    if pose ~= b.pose then
        b.pose = pose
        car.model:SetAttribute("ChasePose", pose)
    end
    local front = along(b.path, b.cum, b.s + b.half * b.faceS)
    local rear = along(b.path, b.cum, b.s - b.half * b.faceS)
    local mid = (front + rear) / 2
    local yaw = math.atan2(front.X - rear.X, front.Y - rear.Y) + b.heading
    local bob = speed > 0 and 0.12 * math.sin((t - b.start) * 11) or 0
    return CFrame.new(mid.X, b.y + b.lift - 0.08 + bob, mid.Y) * CFrame.Angles(0, yaw, 0)
end

-- Whether a touch (or a hook throw, when `hooking`) counts. The crab cannot be caught while it
-- scuttles out, and the two Row C species have their own rules; when it does not count, the
-- second value says why. For a hook, `offset` is where the finder stands in the car's space.
-- `t` and `late` (seconds): a bus caught just after it pulls away from a stop still counts, for a
-- finder on a slow connection whose screen showed it standing (Config.Lag), and for the hook
-- also Config.Reel.busGrace.
function Brain.catchable(car, offset, length, t, late, hooking)
    local b = car.brain
    if not b then return true end
    if b.kind == "crab" and not b.free then return false, "Let it scuttle out first!" end
    if not b.long then return true end
    -- A 21-stud car drags its whole length round the corner out of its stall, so a finder
    -- waiting there would always get it: it cannot be caught until it has bolted clear.
    if not b.free then return false, "Let it pull out first!" end
    if b.kind == "bus" then
        local justLeft = late and t and b.unpausedAt and t - b.unpausedAt <= late
        return b.paused ~= nil or justLeft == true,
            hooking and "It's moving! Hook it at a BUS STOP." or "It won't stop for you! Meet it at a BUS STOP."
    end
    -- The trunk is the rear third. The nose is the model's +Z unless it is built turned round.
    return offset.Z * math.cos(b.heading) < -length / 6,
        hooking and "Get BEHIND it! Only its trunk can be hooked." or "Not the nose! Tag the limo's TRUNK."
end

function Brain.step(car, playerWorld, t, dt)
    local b = car.brain
    if b.long then return stepLong(car, b, t, dt) end
    local cfg = b.cfg
    local player = Vector2.new(playerWorld.X, playerWorld.Z)
    local dist = (player - b.pos).Magnitude
    local pose = "run"
    local speed = dist < Config.Chase.sprintRange and cfg.sprint or cfg.cruise
    if b.dashing then speed, pose = cfg.dash or cfg.sprint + 1.5, "dash" end
    -- Startled: for its first moments on the move a honked car bolts faster than any player.
    if b.mode ~= "doze" and not b.burstEnds then b.burstEnds = t + Config.Chase.burst end
    local bursting = b.burstEnds and t < b.burstEnds
    if bursting then speed = math.max(speed, Config.Chase.burstSpeed) end
    -- A crab always comes out into the A-B aisle, straight at anyone standing in front, so it
    -- bolts until it has scuttled clear (`escape` seconds along the aisle) and cannot be caught
    -- before then.
    if b.kind == "crab" and (b.mode == "exit" or t < (b.crabAt or 0) + cfg.escape) then
        speed = math.max(speed, Config.Chase.burstSpeed)
    end

    -- Pauses: dozing at the start, then tired / tripped / yawning / cornered.
    if b.mode == "doze" then
        if t >= b.untilT or dist < cfg.wakeRange then
            b.mode = "exit"
            b.nextYawn = t + 0.6 + cfg.yawnEvery * (0.8 + 0.4 * math.random())
        else
            speed, pose = 0, "doze"
        end
    end
    if b.paused then
        if t >= b.untilT then
            if b.paused == "cornered" then b.dashing = true; speed, pose = cfg.dash or cfg.sprint + 1.5, "dash" end
            if b.paused == "tired" then b.stamina = cfg.stamina end
            b.paused = nil
        else
            pose = b.paused
            speed = b.paused == "tired" and cfg.tired or 0
        end
    end

    -- Personality triggers while on the move.
    if not b.paused and b.mode ~= "doze" then
        if b.kind == "sprinter" then
            if not bursting then b.stamina = b.stamina - dt end
            if b.stamina <= 0 then
                b.paused, b.untilT = "tired", t + cfg.rest
                pose, speed = "tired", cfg.tired
            elseif b.mode == "run" and dist < cfg.jukeRange and t >= b.nextJuke then
                -- Juke: sidestep away from the finder. A second juke soon after trips it up.
                local perp = Vector2.new(b.dir.Y, -b.dir.X)
                b.latGoal = ((player - b.pos):Dot(perp) > 0 and -1 or 1) * cfg.jukeWidth
                b.nextJuke, b.jukeAt = t + cfg.jukeGap, t
                if t - b.lastJuke < cfg.tripWindow then
                    b.paused, b.untilT, b.lastJuke = "trip", t + cfg.trip, -math.huge
                    pose, speed = "trip", 0
                else
                    b.lastJuke = t
                end
            end
            if t - b.jukeAt > 0.6 then b.latGoal = 0 end
        elseif b.kind == "dozer" and b.mode == "run" and t >= b.nextYawn then
            b.paused, b.untilT = "yawn", t + cfg.yawn
            b.nextYawn = t + cfg.yawn + cfg.yawnEvery * (0.8 + 0.4 * math.random())
            pose, speed = "yawn", 0
        elseif b.kind == "zigzag" and b.mode == "run" then
            b.latGoal = cfg.weave * math.sin((t - b.start) * 4)
        end
    end

    -- Movement.
    if b.mode == "exit" then
        -- Straight out of the stall in its parked orientation: the neighbours are close.
        local goalZ = b.exitZ
        local left = goalZ - b.pos.Y
        local stepLen = speed * dt
        if math.abs(left) <= stepLen then
            b.pos = Vector2.new(b.pos.X, goalZ)
            b.node = b.exitNode
            if b.kind == "crab" then
                b.mode = "crab"
                b.crabDir = b.pos.X >= player.X and 1 or -1
                b.crabAt = t
            else
                b.mode = "run"
                b.target = choose(b, b.node, player)
            end
        else
            b.pos = b.pos + Vector2.new(0, math.sign(left) * stepLen)
        end
        b.yawGoal = 0
    elseif b.mode == "crab" then
        -- Sideways only, along its own aisle, always facing the way it was parked.
        if not b.dashing and not b.paused then b.crabDir = b.pos.X >= player.X and 1 or -1 end
        local limit = b.crabDir > 0 and Brain.east or Brain.west
        local x = b.pos.X + b.crabDir * speed * dt
        if (limit - x) * b.crabDir <= 0 then
            x = limit
            if not b.paused then
                b.dashing = false
                b.paused, b.untilT = "cornered", t + cfg.cornered
                pose, speed = "cornered", 0
                b.crabDir = -b.crabDir
            end
        end
        b.pos = Vector2.new(x, b.pos.Y)
        b.dir = Vector2.new(b.crabDir, 0)
        b.yawGoal = 0
        if speed > 0 and t >= b.nextCone then
            b.nextCone = t + cfg.coneEvery
            dropCone(b, Vector2.new(x - b.crabDir * (b.half.X + 1.6), b.pos.Y + (math.random() * 2 - 1) * 4))
        end
        if b.dashing then
            -- Its own cones go flying when it dashes back through them.
            for i = #b.cones, 1, -1 do
                local cone = b.cones[i]
                local at = cone.Parent and cone:GetPivot().Position
                if not at then
                    table.remove(b.cones, i)
                elseif math.abs(at.X - x) < b.half.X + 1 and math.abs(at.Z - b.pos.Y) < b.half.Y + 1 then
                    cone:Destroy()
                    table.remove(b.cones, i)
                end
            end
        end
    elseif b.mode == "run" then
        local goal = b.target.pos
        local delta = goal - b.pos
        local stepLen = speed * dt
        if delta.Magnitude <= stepLen then
            b.pos = goal
            local arrived = b.target
            b.prev, b.node = b.node, arrived
            b.dashing = false
            if #arrived.nbrs == 1 then
                -- Dead end. With the finder close it is cornered for a moment, then dashes back
                -- out past them; otherwise it just turns round.
                b.target = arrived.nbrs[1]
                if dist < 30 and not b.paused then
                    b.paused, b.untilT = "cornered", t + 1.0
                    pose, speed = "cornered", 0
                end
            else
                b.target = choose(b, arrived, player)
            end
        elseif stepLen > 0 then
            b.pos = b.pos + delta.Unit * stepLen
        end
        local d = b.target.pos - b.pos
        if d.Magnitude > 0.05 then b.dir = d.Unit end
        b.yawGoal = math.atan2(b.dir.X, b.dir.Y) + b.heading
    end

    b.free = b.kind ~= "crab" or (b.mode == "crab" and t >= b.crabAt + cfg.escape)

    -- Smoothing, pose and the final CFrame.
    if b.mode ~= "run" then b.latGoal = 0 end
    b.lat = b.lat + (b.latGoal - b.lat) * math.min(1, dt * 6)
    b.yaw = b.yaw + angleTo(b.yaw, b.yawGoal) * math.min(1, dt * 8)
    local perp = Vector2.new(b.dir.Y, -b.dir.X)
    local at = b.pos + perp * b.lat
    local bob = speed > 0 and 0.14 * math.sin((t - b.start) * 12) or 0
    local tilt = CFrame.identity
    if pose == "doze" then
        bob = 0.05 * math.sin(t * 2.5)
    elseif pose == "yawn" then
        bob = 0.07 * math.sin(t * 3)
    elseif pose == "trip" then
        local f = math.clamp(1 - (b.untilT - t) / cfg.trip, 0, 1)
        tilt = CFrame.Angles(0, 0, 0.3 * math.sin(f * math.pi))
    elseif pose == "cornered" then
        tilt = CFrame.Angles(0, 0.05 * math.sin(t * 40), 0)
    end
    if pose ~= b.pose then
        b.pose = pose
        car.model:SetAttribute("ChasePose", pose)
    end
    return CFrame.new(at.X, b.y + b.lift - 0.08 + bob, at.Y) * CFrame.Angles(0, b.yaw, 0) * tilt
end

function Brain.stop(car)
    if car.brain and car.brain.markers then
        for _, m in ipairs(car.brain.markers) do m:Destroy() end
    end
    car.brain = nil
    car.model:SetAttribute("ChasePose", nil)
    car.model:SetAttribute("CatchRule", nil)
    car.model:SetAttribute("Stretch", nil)
end

return Brain