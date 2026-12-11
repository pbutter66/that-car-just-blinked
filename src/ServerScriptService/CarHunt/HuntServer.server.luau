local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Layout: the lot (map and cars) is Workspace.CarBlinkedLot; modules both sides use are in
-- ReplicatedStorage.CarHunt.Shared, the RemoteEvent in ReplicatedStorage.CarHunt.Remotes; the
-- HUD is StarterGui.HuntGui, driven by StarterPlayerScripts.HuntClient.
local CarHunt = ReplicatedStorage:WaitForChild("CarHunt")
local Shared = CarHunt:WaitForChild("Shared")
local lot = workspace:WaitForChild("CarBlinkedLot")
local Rules = require(script.HuntRules)
local Rig = require(script.CarRig)
local Book = require(Shared.FieldGuide)
local Store = require(script.ProfileStore)
local Progress = require(script.ReleaseProgress)
local Config = require(Shared.BlinkConfig)
local Brain = require(script.ChaseBrain)
local Director = require(script.LotDirector)
local TowReel = require(Shared.TowReel)
local sessions, closing = {}, false
local actions = CarHunt:WaitForChild("Remotes"):WaitForChild("HuntAction")
local carsFolder = lot.ParkedCars
local garages = lot.Garages
local profiles, cars, waitlist = {}, {}, {}
local bays = garages:GetChildren()
table.sort(bays, function(a, b) return a.Name < b.Name end)
local function now() return workspace:GetServerTimeNow() end

-- Imported models may share a default Baseplate. Keep the asphalt just above it.
local externalFloor = workspace:FindFirstChild("Baseplate")
if externalFloor and externalFloor:IsA("BasePart") and externalFloor.Parent ~= lot then
    local floorTop = externalFloor.Position.Y + externalFloor.Size.Y / 2
    local roadTop = lot.Asphalt.Position.Y + lot.Asphalt.Size.Y / 2
    if floorTop >= roadTop - 0.02 and math.abs(floorTop - roadTop) < 12 then
        lot:PivotTo(lot:GetPivot() + Vector3.new(0, floorTop - roadTop + 0.08, 0))
    end
end
-- An empty Studio baseplate may include a stock spawn on top of the hunt row.
local stockSpawn = workspace:FindFirstChild("SpawnLocation")
if externalFloor and stockSpawn and stockSpawn:IsA("SpawnLocation") then
    local offset = lot.Asphalt.CFrame:PointToObjectSpace(stockSpawn.Position)
    local half = lot.Asphalt.Size / 2
    if math.abs(offset.X) < half.X and math.abs(offset.Z) < half.Z and math.abs(offset.Y) < 8 then
        stockSpawn.Enabled = false
        stockSpawn.Transparency = 1
        stockSpawn.CanCollide, stockSpawn.CanTouch, stockSpawn.CanQuery = false, false, false
        for _, mark in ipairs(stockSpawn:GetChildren()) do
            if mark:IsA("Decal") or mark:IsA("Texture") then mark.Transparency = 1 end
        end
    end
end
-- After the floor adjustment above, so cones sit on the asphalt where it ended up.
Brain.setup(lot, Config)
local templates = {}
local previews = Instance.new("Folder")
previews.Name = "CarBlinkedBookModels"
previews.Parent = ReplicatedStorage
for _, model in ipairs(carsFolder:GetChildren()) do
    local species = model.Kind.Value
    if species ~= "" and not templates[species] then
        local template = model:Clone()
        templates[species] = template
        local preview = template:Clone()
        preview.Name = species
        Rig.prepare(preview, species)
        Rig.preview(preview, species)
        -- Turn the Book and catch-card copy so its face (and clue side) meets the camera.
        local turn = preview:GetAttribute("PreviewTurn") or preview:GetAttribute("HeadingOffset")
        if turn then preview.Body.PivotOffset = CFrame.Angles(0, turn, 0) end
        preview:PivotTo(CFrame.new())
        preview.Parent = previews
    end
end
local horns = {}
for tier, data in ipairs(Book.Horns) do horns[tier] = Rig.horn(tier, data.name) end

local function send(p, kind, ...)
    if p.ready and p.player.Parent == Players then actions:FireClient(p.player, kind, ...) end
end

local function mark(p, name)
    if not p.started or p.marks[name] then return end
    p.marks[name] = math.max(0, now() - p.started)
    if RunService:IsStudio() then
        if workspace:GetAttribute("ShowMetrics") then print(string.format("[Car Hunt] Bay %02d | %s | %.1fs", p.number or 0, name, p.marks[name])) end
    end
end

-- Phase 1 tuning numbers (time to identify, wrong honks, chase results), Studio output only.
local function metric(fmt, ...)
    if RunService:IsStudio() and workspace:GetAttribute("ShowMetrics") then print("[Car Hunt metrics] " .. string.format(fmt, ...)) end
end

local function sync(p)
    local player = p.player
    player:SetAttribute("HuntTier", p.tier)
    for i, species in ipairs(Book.Species) do player:SetAttribute("HuntOwned" .. i, p.owned[species.name] or 0) end
    for i = 1, 3 do player:SetAttribute("HuntStand" .. i, p.stands[i] or "") end
    player:SetAttribute("HuntCoins", p.coins)
    player:SetAttribute("HuntRate", p.rate)
    player:SetAttribute("HuntTrained", p.trained)
    player:SetAttribute("HuntBay", p.number or 0)
    for _, u in ipairs(Book.Upgrades) do player:SetAttribute("HuntUp" .. u.key, Rules.level(p, u.key)) end
end

-- Turbo Sneakers: run speed on top of StarterPlayer.CharacterWalkSpeed.
local function applySpeed(p, character)
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = game:GetService("StarterPlayer").CharacterWalkSpeed + Rules.bonus(p, "Shoes") end
end

local function liveRoot(player)
    local character = player.Character
    if not character then return nil end
    local hum = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if hum and hum.Health > 0 then return root end
end

local function register(model, species, owner, tier)
    model.PrimaryPart = model.Body
    local state = {
        model = model, species = species, owner = owner, phase = "parked", tier = tier,
        home = model:GetPivot(), parts = {}, yaw = 0,
        -- Public cars start dormant; the director wakes a few at a time.
        dormant = species ~= nil and owner == nil,
    }
    if species then Rig.prepare(model, species) end
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            state.parts[p] = {p.Transparency, p.CanCollide, p.CanQuery}
        end
    end
    local localX = lot.Asphalt.CFrame:PointToObjectSpace(state.home.Position).X
    state.turn = localX <= 0 and 1 or -1
    model:SetAttribute("OwnerId", owner and owner.player.UserId or nil)
    model:SetAttribute("HuntState", "parked")
    model:SetAttribute("Dormant", state.dormant)
    cars[model] = state
    return state
end

local rowNumber = {A = 1, B = 2, C = 3}
for _, model in ipairs(carsFolder:GetChildren()) do
    local species = model.Kind.Value
    register(model, species ~= "" and species or nil, nil, rowNumber[model.Name:sub(1,1)])
end
local nextA = 0
local function refill(car)
    local tier = car.tier
    -- A stall keeps its family, so the look-alike rows stay mixed the same way.
    local species = car.species
    if species and templates[species] then
        -- keep it
    elseif tier == 1 then
        nextA = 1 - nextA
        species = nextA == 1 and "Sneaker Sedan" or "Wagback"
    elseif tier == 2 then
        species = math.random(3) <= 2 and "Yawn Van" or "Cone Crab"
    else
        species = math.random(5) == 1 and "Busipede" or "Stretch Limo"
    end
    -- Refill only the vacant stall. Another player's selected decoy stays in place.
    local newHome, slot = car.home, car.model.Name
    cars[car.model] = nil
    car.model:Destroy()
    local model = templates[species]:Clone()
    model.Name = slot
    model:PivotTo(newHome)
    register(model, species, nil, tier)
    model.Parent = carsFolder
end

local function phase(car, name)
    car.phase = name
    car.model:SetAttribute("HuntState", name)
end

-- Tow reel: which Config.Reel profile a car uses (nil: it is still caught by touch).
local function reelKey(car)
    local key = car.owner and "Practice" or car.species
    return Config.Reel.profiles[key] and key or nil
end
-- Seconds into the chase before the hook can be thrown (a profile can set its own armAfter).
local function armOf(car)
    local key = reelKey(car)
    local profile = key and Config.Reel.profiles[key]
    return profile and profile.armAfter or Config.Reel.armAfter
end
local function unhook(car)
    if not car.hook then return end
    car.hook = nil
    for _, name in ipairs({"HookedBy", "ReelTension", "ReelProgress", "ReelPhase", "ChasePose"}) do
        car.model:SetAttribute(name, nil)
    end
end

local function park(car)
    Rules.release(car)
    unhook(car)
    car.yaw = 0
    car.model:PivotTo(car.home)
    for part, props in pairs(car.parts) do
        part.Transparency, part.CanCollide, part.CanQuery = props[1], props[2], props[3]
    end
    car.model:SetAttribute("Finder", nil)
    car.model:SetAttribute("EndsAt", nil)
    car.model:SetAttribute("HookFrom", nil)
    Brain.stop(car)
    phase(car, "parked")
end

local function hide(car, t)
    for part in pairs(car.parts) do
        part.Transparency, part.CanCollide, part.CanQuery = 1, false, false
    end
    car.wake = t + Rules.Refill
    phase(car, "hidden")
end

local function removePractice(p)
    local practice = p.practice
    if not practice then return end
    Rules.release(practice)
    cars[practice.model] = nil
    practice.model:Destroy()
    p.practice = nil
end

local function endMiss(car, t, message)
    local p = car.finder
    unhook(car)
    if p then send(p, "miss", message) end
    Rules.release(car)
    Brain.stop(car)
    if car.owner then
        park(car)
    else
        car.settle, car.still = t, car.model:GetPivot()
        phase(car, "hiding")
    end
end

local function displays(p)
    for i = 1, 3 do
        local name = p.stands[i]
        local pad = p.bay["Stand" .. i]
        local old = pad:GetAttribute("Displayed")
        if old ~= name then
            -- Each slot owns its miniature, so a ranking change can move a species safely.
            local previous = p.bay.Displays:FindFirstChild("Slot" .. i)
            if previous then previous:Destroy() end
            if name then
                local display = Rig.display(previews[name], pad, name)
                display.Name = "Slot" .. i
                display:SetAttribute("Species", name)
            end
            pad:SetAttribute("Displayed", name)
        end
        p.bay["StandSign" .. i].Lettering.Label.Text = name or ("STAND  " .. i)
    end
end

local function caught(car, p, t)
    local ok, reward = Rules.award(p, car)
    if not ok then return end
    local towed = reelKey(car) ~= nil
    unhook(car)
    if not car.owner then
        metric("chase %s %s CAUGHT after %.1fs by bay %02d (+%d coins, streak now %d)", car.model.Name, car.species,
            t - car.start - Rules.Reveal, p.number or 0, reward, p.idStreak or 0)
        p.player:SetAttribute("HuntIdStreak", p.idStreak or 0)
    end
    Brain.stop(car)
    Progress.observe(p, 3)
    Progress.badge(p, "FirstCatch")
    if car.species == "Busipede" then Progress.badge(p, "BusSpotter") end
    if not p.nextPay then p.nextPay = t + 1 end
    local species = car.species
    -- Repeat catches can reorder the best three too; displays() only rebuilds slots that changed.
    displays(p)
    local slot = table.find(p.stands, species)
    local pad = slot and p.bay["Stand" .. slot]
    car.model:SetAttribute("HuntState", "caught")
    car.settle = t
    car.still = car.model:GetPivot()
    sync(p)
    mark(p, "first catch")
    if not car.owner then mark(p, "first public catch") end
    send(p, "catch", species, p.owned[species], pad, p.rate, reward, towed)
end

-- While hooked, the car strains against the cable and is pulled in toward its finder: where it
-- was hooked at progress 0, landAt studs away when landed. A surge shakes it hard.
local function stepReel(car, t, dt, root)
    local h, R = car.hook, Config.Reel
    local s = h.state
    local result = TowReel.step(s, dt, h.hold, R.leeway)
    local m = car.model
    local surge = TowReel.phase(s, s.time)
    m:SetAttribute("ReelTension", math.floor(s.tension + 0.5))
    m:SetAttribute("ReelProgress", math.floor(s.progress + 0.5))
    m:SetAttribute("ReelPhase", surge)
    m:SetAttribute("ChasePose", surge == 2 and "dash" or "strain")
    local p = h.by
    if result == "landed" then
        metric("reel %s %s LANDED in %.1fs by bay %02d", m.Name, car.species or "?", s.time, p.number or 0)
        caught(car, p, t)
        return
    elseif result then
        metric("reel %s %s %s after %.1fs by bay %02d (tension %.0f, progress %.0f%%)", m.Name, car.species or "?",
            string.upper(result), s.time, p.number or 0, s.tension, s.progress)
        endMiss(car, t, result == "snapped" and "The cable snapped! It got away." or "The hook slipped off! It got away.")
        return
    end
    local here = m:GetPivot().Position
    local away = Vector3.new(here.X - root.Position.X, 0, here.Z - root.Position.Z)
    if away.Magnitude > 0.1 then h.dir = away.Unit end
    local land = h.land or R.landAt
    local d = land + (h.dist0 - land) * (1 - s.progress / 100)
    local at = root.Position + h.dir * d
    local lp = car.home:PointToObjectSpace(Vector3.new(at.X, car.home.Position.Y, at.Z))
    local flee = car.home:VectorToObjectSpace(h.dir)
    local heading = math.atan2(flee.X, flee.Z) + (m:GetAttribute("HeadingOffset") or 0)
    local diff = math.atan2(math.sin(heading - car.yaw), math.cos(heading - car.yaw))
    car.yaw = car.yaw + diff * math.min(1, dt * 6)
    local shake = surge == 2 and 0.22 or (surge == 1 and 0.08 or 0.03)
    local lift = (m:GetAttribute("RevealLift") or 0.90) - 0.08 + 0.1 * math.sin(t * 17)
    m:PivotTo(car.home * CFrame.new(lp.X + math.sin(t * 43) * shake, lift, lp.Z + math.cos(t * 37) * shake)
        * CFrame.Angles(0, car.yaw + math.sin(t * 29) * shake * 0.25, 0))
end

-- Lag compensation (Config.Lag): a chasing car's recent pivots, so a touch or a hook throw can be
-- checked against where the car was when the finder's screen showed it.
local function remember(car, t, cf)
    local trail = car.trail
    if not trail then trail = {}; car.trail = trail end
    trail[#trail + 1] = {t, cf}
    while #trail > 1 and t - trail[1][1] > Config.Lag.maxPing * Config.Lag.far + 0.2 do table.remove(trail, 1) end
end
-- Runs test(pivot) on each remembered pivot from `near` to `far` round trips ago (plus a frame),
-- newest first, and returns the first answer that isn't nil.
local function rewound(car, t, lag, test)
    local trail = car.trail
    if not trail then return nil end
    local from, to = t - lag * Config.Lag.far - 0.05, t - lag * Config.Lag.near
    for i = #trail, 1, -1 do
        local e = trail[i]
        if e[1] < from then break end
        if e[1] <= to then
            local r = test(e[2])
            if r ~= nil then return r end
        end
    end
    return nil
end
local function pingOf(player)
    return math.clamp(player:GetNetworkPing(), 0, Config.Lag.maxPing)
end

local function stepCar(car, t, dt)
    local p = car.finder
    if car.phase == "reveal" or car.phase == "chase" then
        local root = p and liveRoot(p.player)
        if not root then endMiss(car, t, "The car parked again."); return end
        local elapsed = t - car.start
        if elapsed < Rules.Reveal then
            local f = elapsed / Rules.Reveal
            car.model:PivotTo(car.home * CFrame.new(0, -0.33 * math.sin(2 * math.pi * f) + (car.model:GetAttribute("RevealLift") or 0.90) * f, 0))
            if f > 0.27 then Rig.show(car.model, true) end
            return
        end
        -- Hooked: the reel replaces the chase (and its time limit) until it is landed or lost.
        if car.hook then stepReel(car, t, dt, root); return end
        local chaseTime = car.chaseTime or Rules.Chase
        if elapsed >= Rules.Reveal + chaseTime then
            if not car.owner then
                metric("chase %s %s ESCAPED after %.1fs (bay %02d)", car.model.Name, car.species, chaseTime, p.number or 0)
            end
            endMiss(car, t, car.owner and "It hid. Try the wiper again!" or "It got away! Watch the row for another clue.")
            return
        end
        if car.phase ~= "chase" then
            Rig.show(car.model, true)
            phase(car, "chase")
        end
        local cf
        if car.brain then
            -- Public Row A/B species: their own chase personality on the lane network.
            cf = Brain.step(car, root.Position, t, dt)
        else
            -- Practice cars keep their fixed escape routes.
            local along = (elapsed - Rules.Reveal) / Rules.Chase
            local x, z, dx, dz = Rules.sample(car.path, along)
            local length = car.model.Body.Size.Z
            if length >= 18 then
                -- A bus or limo steers like a long vehicle: both axles stay on the route, so its
                -- tail follows the nose round the turn instead of swinging into the next stall.
                local half = length * 0.375
                local fx, fz = Rules.sample(car.path, along, half)
                local bx, bz = Rules.sample(car.path, along, -half)
                x, z = (fx + bx) / 2, (fz + bz) / 2
                car.yaw = math.atan2(fx - bx, fz - bz) + (car.model:GetAttribute("HeadingOffset") or 0)
            else
                local heading = math.atan2(dx, dz) + (car.model:GetAttribute("HeadingOffset") or 0)
                if math.abs(z) < 10 and math.abs(x) < 0.01 then heading = 0 end
                local diff = math.atan2(math.sin(heading - car.yaw), math.cos(heading - car.yaw))
                car.yaw = car.yaw + diff * math.min(1, dt * 7)
            end
            cf = car.home * CFrame.new(x, (car.model:GetAttribute("RevealLift") or 0.90) - 0.08 + 0.14 * math.sin(elapsed * 12), z) * CFrame.Angles(0, car.yaw, 0)
        end
        car.model:PivotTo(cf)
        local offset = cf:PointToObjectSpace(root.Position)
        local size = car.model.Body.Size
        local moved = root.Position - car.honkOrigin
        if moved.X*moved.X + moved.Z*moved.Z >= 9 then car.pursued = true end
        local grace = car.brain and Config.Chase.grace or 0
        -- A stretched limo is longer than its parked body.
        local length = size.Z + (car.brain and car.brain.extra or 0)
        -- Every public species and the practice car is towed in (Config.Reel.profiles), not caught
        -- by touch: a touch that would have counted does nothing now, but one that would not (the
        -- limo's nose, a bus on the move, a crab still scuttling out) still shoves you aside.
        -- Lag compensation: if the car isn't touched where it is now, try where it was about one to
        -- one and a half round trips ago, which is what this finder's screen showed (Config.Lag).
        local lag = pingOf(p.player)
        remember(car, t, cf)
        local touch, extra = offset, 0
        if lag > 0.03 and not Rules.contact(offset.X, offset.Y, offset.Z, size.X, length) then
            local room = lag * Config.Lag.touch
            local o = rewound(car, t, lag, function(past)
                local o = past:PointToObjectSpace(root.Position)
                return Rules.contact(o.X, o.Y, o.Z, size.X, length, room) and o or nil
            end)
            if o then touch, extra = o, room end
        end
        local towed = reelKey(car) ~= nil
        if car.pursued and elapsed >= Rules.Reveal + grace
            and Rules.contact(touch.X, touch.Y, touch.Z, size.X, length, extra) then
            local ok, why = Brain.catchable(car, touch, length, t, lag * Config.Lag.stop, towed)
            if ok then
                if not towed then caught(car, p, t) end
            elseif t >= (car.shoveAt or 0) then
                -- Row C: a touch that does not count shoves the finder aside, and says why.
                car.shoveAt = t + Config.Chase.shoveCooldown
                local side = cf.RightVector * (offset.X >= 0 and 1 or -1)
                send(p, "shove", Vector3.new(side.X, 0, side.Z).Unit, why)
                metric("chase %s %s shoved bay %02d at %.1fs (touch at z %.1f of %.1f)", car.model.Name, car.species,
                    p.number or 0, elapsed - Rules.Reveal, offset.Z, length)
            end
        end
    elseif car.phase == "caught" then
        local f = math.clamp((t - car.settle) / 0.4, 0, 1)
        car.model:PivotTo(car.still * CFrame.new(0, math.sin(f * math.pi) * 1.4, 0))
        if f >= 1 then
            if car.owner then removePractice(car.owner) else hide(car, t) end
        end
    elseif car.phase == "hiding" then
        local f = math.min(1,(t-car.settle)/0.30)
        car.model:PivotTo(car.still * CFrame.new(0,-((car.model:GetAttribute("RevealLift") or 0.93) - 0.08)*f,0))
        if f >= 0.55 then Rig.show(car.model,false) end
        if f >= 1 then hide(car,t) end
    elseif car.phase == "hidden" and t >= car.wake then
        return true
    end
    return false
end

local function equip(p, character)
    local hum = character:WaitForChild("Humanoid", 8)
    local bag = p.player:WaitForChild("Backpack", 8)
    if not hum or not bag or p.player.Character ~= character or not character.Parent or not p.bay then return end
    local name = Book.Horns[p.tier].name
    local tool
    for _, container in ipairs({character, bag}) do
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and item:GetAttribute("CarBlinkHorn") then
                if item.Name == name and not tool then tool = item else item:Destroy() end
            end
        end
    end
    if not tool then tool = horns[p.tier]:Clone(); tool.Parent = bag end
    hum:EquipTool(tool)
    applySpeed(p, character)
end

-- Where this player's horn is right now: "held", "bag" or nil (nowhere).
local function hornAt(p, character)
    local name = Book.Horns[p.tier].name
    local held = character and character:FindFirstChild(name)
    if held and held:IsA("Tool") and held:GetAttribute("CarBlinkHorn") then return "held" end
    local stowed = p.player:FindFirstChild("Backpack") and p.player.Backpack:FindFirstChild(name)
    if stowed and stowed:IsA("Tool") and stowed:GetAttribute("CarBlinkHorn") then return "bag" end
    return nil
end

local function arrive(p, character)
    if not p.bay or not character then return end
    -- CharacterAdded fires before the character is parented to Workspace, and equip() can only hand
    -- over the horn once it is there. On a fast join every player arrives through this path.
    local deadline = os.clock() + 8
    while not character:IsDescendantOf(workspace) and os.clock() < deadline do
        if p.player.Character ~= character then return end
        task.wait()
    end
    local root = character:WaitForChild("HumanoidRootPart", 8)
    if not root or profiles[p.player] ~= p or p.player.Character ~= character or not p.bay
        or not character:IsDescendantOf(workspace) then return end
    character:PivotTo(p.bay.EntrySpawn.CFrame * CFrame.new(0, 3.4, 0))
    equip(p, character)
    p.arrivals = p.arrivals + 1
    p.player:SetAttribute("HuntArrival", p.arrivals)
    metric("arrived bay %02d (arrival %d): horn %s, still the current character %s", p.number or 0, p.arrivals,
        tostring(hornAt(p, character)), tostring(p.player.Character == character))
end

-- A two-player test twice saw the second player to join arrive with no horn at all (not held, not
-- in the backpack), even though equip() had run and the first player was fine. Respawning fixed it.
-- So for the first 10 s after a player gets a bay, look at whatever their current character is and
-- hand the horn over again if it is missing: in hand for the first 3 s, then anywhere (they may put
-- it away on purpose). The honk handler's own fallback still covers anything this misses.
local function keepHorn(p)
    task.spawn(function()
        local started, tries, lastAt = os.clock(), 0, "?"
        while os.clock() - started < 10 and not p.gone do
            local character = p.player.Character
            local hum = character and character:FindFirstChildOfClass("Humanoid")
            if character and hum and hum.Health > 0 and character:IsDescendantOf(workspace) and p.bay then
                lastAt = tostring(hornAt(p, character))
                local at = hornAt(p, character)
                local fine = at == "held" or (at == "bag" and os.clock() - started >= 3)
                if not fine then
                    tries = tries + 1
                    equip(p, character)
                end
            end
            task.wait(0.25)
        end
        metric("horn check bay %02d: %d extra tries, horn was %s at the last check, arrivals %d", p.number or 0, tries, lastAt, p.arrivals)
    end)
end

local function assign(p, bay, number)
    p.bay, p.number = bay, number
    bay:SetAttribute("Occupied", true)
    bay.GarageSign.Lettering.Label.Text = string.format("%02d   /   %s", number, p.player.DisplayName)
    p.player.RespawnLocation = bay.EntrySpawn
    Progress.sign(p)
    Progress.begin(p)
    if not p.trained then
        local model = templates.Wagback:Clone()
        model.Name = "Practice" .. bay.Name
        model:PivotTo(bay.EntrySpawn.CFrame * CFrame.new(0, 2.57, -15))
        p.practice = register(model, "Wagback", p, 1)
        model.Parent = carsFolder
    end
    displays(p)
    if p.rate > 0 then p.nextPay = now() + 1 end
    sync(p)
    if p.player.Character then task.spawn(arrive, p, p.player.Character) end
    keepHorn(p)
end

local function save(p, final)
    if final then
        if p.finalizing then return end
        p.finalizing = true
        while p.saving do task.wait(0.05) end
    elseif p.saving or p.finalizing then return end
    p.saving = true
    local ok, why = Store.write(p.session, Store.snapshot(p), final)
    p.saving = false
    if final then
        sessions[p] = nil
        if not ok then warn("[Car Hunt] final save failed", p.player.UserId, why) end
        return
    end
    if not ok and (why == "lost" or why == "invalid") then
        p.frozen = true
        p.player:SetAttribute("HuntSave", "blocked")
        if p.chase then endMiss(p.chase, now(), "Save session ended.") end
        p.player:Kick("Your save session changed. Please rejoin to reload your garage.")
    elseif not p.gone then
        p.player:SetAttribute("HuntSave", ok and "online" or "retry")
    end
end

local function join(player)
    if closing or profiles[player] then return end
    local p = {player=player, owned={}, order={}, stands={}, coins=0, tier=1, rate=0, upgrades={},
        trained=false, marks={}, lastHonk=-math.huge, lastPing=-math.huge, arrivals=0,
        idStreak=0, wrongSinceId=0, jamUntil=0}
    player:SetAttribute("HuntIdStreak", 0)
    profiles[player], sessions[p] = p, true
    -- HuntClient waits for this attribute before it says "ready".
    player:SetAttribute("HuntSave","loading")
    local session, record = Store.open(player.UserId)
    if not session then
        sessions[p] = nil
        if not p.gone then
            p.frozen = true
            player:SetAttribute("HuntSave", "blocked")
            warn("[Car Hunt] profile not opened", player.UserId, record)
        end
        return
    end
    p.session = session
    p.coins, p.tier, p.trained, p.owned, p.order = record.coins, record.tier, record.trained, record.owned, record.order
    p.visited, p.revealed, p.spotted, p.streak = record.visited, record.revealed, record.spotted, record.streak
    p.upgrades = {}
    for key, level in pairs(record.upgrades or {}) do p.upgrades[key] = level end
    p.stands, p.rate = Rules.income(p)
    if p.gone or closing or player.Parent ~= Players then save(p,true); return end
    Progress.restoreBadges(p)
    p.nextSave = now() + 35 + math.random(0,6)
    player:SetAttribute("HuntSave", session.localOnly and "local" or "online")
    player.CharacterAdded:Connect(function(c) arrive(p, c) end)
    player.CharacterRemoving:Connect(function()
        if p.chase then endMiss(p.chase, now(), "Try again when you return.") end
    end)
    local assigned = false
    for number, bay in ipairs(bays) do
        if not bay:GetAttribute("Occupied") then
            assign(p, bay, number)
            assigned = true
            break
        end
    end
    if not assigned then table.insert(waitlist, p); sync(p) end
end

local function leave(player)
    local p = profiles[player]
    if not p or p.gone then return end
    p.gone = true
    if p.chase then endMiss(p.chase, now(), "The car parked again.") end
    removePractice(p)
    profiles[player] = nil
    if p.bay then
        p.bay.GarageSign.Lettering.DotTrim.Visible = false
        p.bay.Displays:ClearAllChildren()
        for i = 1, 3 do
            p.bay["Stand" .. i]:SetAttribute("Displayed", nil)
            p.bay["StandSign" .. i].Lettering.Label.Text = "STAND  " .. i
        end
        p.bay:SetAttribute("Occupied", false)
        p.bay.GarageSign.Lettering.Label.Text = string.format("GARAGE   /   %02d", p.number)
        while not closing and #waitlist > 0 do
            local waiting = table.remove(waitlist, 1)
            if profiles[waiting.player] then assign(waiting, p.bay, p.number); break end
        end
    else
        local i = table.find(waitlist, p)
        if i then table.remove(waitlist, i) end
    end
    if p.session then task.spawn(save,p,true) end
end

actions.OnServerEvent:Connect(function(player, kind, target)
    local p = profiles[player]
    if not p then return end
    if kind == "ready" then
        if not p.ready then
            p.ready, p.started = true, now()
            mark(p, "fresh run")
            Progress.begin(p)
        end
        return
    end
    if not p.ready or not p.session or not p.bay or p.gone or p.frozen or closing then return end
    local t = now()
    if kind == "garageViewed" then
        if p.trained then Progress.observe(p, 4) end
        return
    end
    if kind == "buy" then
        local upgrade = Book.Horns[p.tier + 1]
        if not upgrade or target ~= p.tier + 1 or not p.trained then return end
        if p.coins < upgrade.price then send(p,"hint","You need " .. (upgrade.price-p.coins) .. " more coins.");return end
        p.coins, p.tier = p.coins - upgrade.price, p.tier + 1
        Progress.observe(p, 5)
        sync(p)
        if player.Character then task.spawn(equip,p,player.Character) end
        send(p,"upgrade",upgrade.name,upgrade.row)
        return
    elseif kind == "boost" then
        -- Buy the next level of a coin upgrade (Book.Upgrades). target is its key, e.g. "Luck".
        local u = type(target) == "string" and Book.UpgradeByKey[target]
        if not u or not p.trained then return end
        local level = Rules.level(p, u.key)
        local cost = Book.upgradeCost(u, level)
        if not cost then return end
        if p.coins < cost then send(p, "hint", "You need " .. (cost - p.coins) .. " more coins."); return end
        p.coins = p.coins - cost
        p.upgrades[u.key] = level + 1
        p.stands, p.rate = Rules.income(p)
        if p.rate > 0 and not p.nextPay then p.nextPay = t + 1 end
        applySpeed(p, player.Character)
        sync(p)
        metric("boost %s to level %d for %d coins (bay %02d)", u.key, level + 1, cost, p.number or 0)
        send(p, "boost", u.key, level + 1)
        return
    elseif kind == "ping" then
        local car = typeof(target) == "Instance" and cars[target]
        local root = liveRoot(player)
        if not car or not root or car.phase ~= "parked" or t - p.lastPing < 3 then return end
        if (root.Position-car.model.Body.Position).Magnitude > 100 then return end
        p.lastPing = t
        actions:FireAllClients("ping",car.model,player.DisplayName)
        return
    end
    if kind == "hook" then
        -- Throw the tow hook at the car you are chasing. It reaches Config.Reel.range studs.
        local car = typeof(target) == "Instance" and cars[target] or nil
        local root = liveRoot(player)
        if not car or not root or p.chase ~= car or car.phase ~= "chase" or car.hook then return end
        local key = reelKey(car)
        if not key or t < (p.hookAt or -math.huge) + Config.Reel.cooldown then return end
        if t < car.start + Rules.Reveal + armOf(car) then
            send(p, "hookMiss", "Not yet! Let it bolt, then chase it.")
            return
        end
        p.hookAt = t
        local body = car.model.Body.Position
        local flat = Vector3.new(body.X - root.Position.X, 0, body.Z - root.Position.Z)
        -- A car longer than a Row A car is hooked and landed by its nearer end (TowReel.trim).
        local trim = TowReel.trim(car.model.Body.Size.Z)
        -- Lag compensation: also measure to where the car was when this player's screen showed it
        -- (Config.Lag).
        local lag = pingOf(player)
        local reach = flat.Magnitude - trim
        if lag > 0.03 then
            local bodyRel = car.model:GetPivot():ToObjectSpace(car.model.Body.CFrame)
            rewound(car, t, lag, function(past)
                local pb = past * bodyRel
                reach = math.min(reach, Vector3.new(pb.X - root.Position.X, 0, pb.Z - root.Position.Z).Magnitude - trim)
                return nil
            end)
        end
        if reach > Config.Reel.range + Config.Reel.reachSlack + lag * Config.Lag.reach then
            send(p, "hookMiss", "Too far! Get closer, then HOOK it.")
            return
        end
        -- The same rules a touch used to need: the limo only from behind, the bus only while it
        -- stands at a stop (or just after, Config.Reel.busGrace), nothing while a long car is still
        -- pulling out or a crab is still scuttling out.
        if car.brain then
            local length = car.model.Body.Size.Z + (car.brain.extra or 0)
            local late = lag * Config.Lag.stop + (car.brain.kind == "bus" and Config.Reel.busGrace or 0)
            local ok, why = Brain.catchable(car, car.model:GetPivot():PointToObjectSpace(root.Position), length, t, late, true)
            if not ok and lag > 0.03 and car.brain.kind == "limo" then
                -- Where the limo was when this finder's screen showed it.
                ok = rewound(car, t, lag, function(past)
                    return Brain.catchable(car, past:PointToObjectSpace(root.Position), length, t, late, true) and true or nil
                end) == true
            end
            if not ok then
                metric("hook %s %s refused for bay %02d at %.1fs into the chase: %s", car.model.Name, car.species or "?",
                    p.number or 0, t - car.start - Rules.Reveal, tostring(why))
                send(p, "hookMiss", why)
                return
            end
        end
        local cfg = Config.Reel.profiles[key]
        local surges = TowReel.surges(cfg, Random.new(), Config.Reel.maxTime)
        local land = Config.Reel.landAt + trim
        car.hook = {by = p, start = t, hold = false, key = key, state = TowReel.new(Config.Reel, cfg, surges),
            land = land, dist0 = math.max(flat.Magnitude, land + 2), dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.xAxis}
        car.pursued = true
        local _, yaw = car.home:ToObjectSpace(car.model:GetPivot()):ToOrientation()
        car.yaw = yaw
        car.model:SetAttribute("HookedBy", player.UserId)
        mark(p, "first hook")
        metric("hook %s %s by bay %02d from %.1f studs, %.1fs into the chase", car.model.Name, car.species or "?",
            p.number or 0, flat.Magnitude, t - car.start - Rules.Reveal)
        send(p, "hooked", car.model, t, surges, key)
        return
    elseif kind == "reel" then
        local car = p.chase
        if car and car.hook and car.hook.by == p then car.hook.hold = target == true end
        return
    end
    if kind ~= "honk" then return end
    if t - p.lastHonk < Rules.Cooldown then return end
    local root = liveRoot(player)
    if not root then return end
    -- A wrong honk jams the horn for a moment.
    if t < p.jamUntil then send(p, "result", "jammed"); return end
    p.lastHonk = t
    local tool = player.Character:FindFirstChild(Book.Horns[p.tier].name)
    if not tool or not tool:GetAttribute("CarBlinkHorn") then
        -- The horn is in the backpack (or never reached them): put it back in their hand and honk
        -- anyway, so the press isn't wasted.
        equip(p, player.Character)
        tool = player.Character and player.Character:FindFirstChild(Book.Horns[p.tier].name)
        if not tool or not tool:GetAttribute("CarBlinkHorn") then
            send(p, "hint", "Horn equipped. Try again.")
            return
        end
    end
    local car = typeof(target) == "Instance" and cars[target] or nil
    if car and (car.phase == "hidden" or car.phase == "hiding") then car = nil end
    local distance = car and (root.Position - car.model.Body.Position).Magnitude or math.huge
    local result = Rules.honk(p, car, distance)
    mark(p, "first honk")
    if p.trained and car and not car.owner and not p.chase then mark(p, "next public honk") end
    -- A synchronous claim prevents two finders winning the same reveal.
    if result == "reveal" then
        local approach = car.home:PointToObjectSpace(root.Position)
        -- A 21-stud bus or limo cannot turn in the 12-stud lane in front of the mall without
        -- sweeping the storefront and its neighbours, so long cars always escape into the wide
        -- B-C aisle. Shorter cars still run away from the finder.
        local long = car.model.Body.Size.Z >= 18
        car.path = Rules.route(car.owner ~= nil, car.turn, approach.Z >= 0 and not long, long)
        Rules.claim(p, car, t, root.Position)
        car.trail = nil
        -- Public species run with their own personality: Rows A and B on the lane network,
        -- Row C on its long lane.
        car.chaseTime = Rules.Chase
        if not car.owner and Brain.start(car, root.Position, t) then
            car.chaseTime = car.brain.cfg.time
        end
        for part in pairs(car.parts) do part.CanCollide = false end
        car.model:SetAttribute("Finder", player.DisplayName)
        car.model:SetAttribute("EndsAt", t + Rules.Reveal + car.chaseTime)
        car.model:SetAttribute("HookFrom", t + Rules.Reveal + armOf(car))
        phase(car, "reveal")
        mark(p, "first reveal")
        p.revealed = true
        Progress.observe(p, 2)
        Progress.badge(p, "FirstHonk")
        if not car.owner then
            metric("reveal %s %s by bay %02d: identified %.1fs after it woke, %d wrong honk(s) first, streak %d",
                car.model.Name, car.species, p.number or 0, t - (car.wokeAt or t), p.wrongSinceId, p.idStreak)
            p.wrongSinceId = 0
            local unlocked = Progress.clue(p, car.species)
            Progress.sign(p)
            if unlocked then send(p, "signUnlocked") end
        end
    end
    -- Its life moved on a moment ago: the player saw it move and was only late, so no penalty.
    if result == "decoy" and car.sleptAt and t - car.sleptAt < Config.Honk.lateGrace then
        result = "moved"
        metric("late honk at %s (%s) by bay %02d: its life moved %.1fs ago, forgiven", car.model.Name,
            car.species or "decoy", p.number or 0, t - car.sleptAt)
    end
    actions:FireAllClients("pulse", root.Position, player.UserId)
    -- What made a wrongly honked car move, so the player learns which movements do not count.
    local cause
    if result == "decoy" then
        if car.bumpedAt and t - car.bumpedAt < Config.Ambient.blame then cause = car.bumpedBy end
        Progress.clue(p, nil)
        Progress.sign(p)
        -- Consequences: the horn jams, the car's alarm goes off, living cars nearby freeze for a
        -- while, and the identification streak resets.
        p.jamUntil = t + Config.Honk.jam
        p.idStreak = 0
        p.wrongSinceId = p.wrongSinceId + 1
        player:SetAttribute("HuntIdStreak", 0)
        car.alarmUntil = t + Config.Honk.alarm
        actions:FireAllClients("alarm", car.model)
        local spooked = 0
        for _, other in pairs(cars) do
            if other ~= car and not other.owner and not other.dormant and other.phase == "parked"
                and (other.model.Body.Position - car.model.Body.Position).Magnitude <= Config.Honk.spookRadius then
                other.model:SetAttribute("SpookedUntil", t + Config.Honk.spookTime)
                spooked = spooked + 1
            end
        end
        if not cause and spooked > 0 then cause = "spook" end
        metric("WRONG honk at %s (%s, dormant) by bay %02d: %d living car(s) spooked, cause %s", car.model.Name,
            car.species or "decoy", p.number or 0, spooked, tostring(cause))
    end
    send(p, "result", result, car and car.model or nil, cause)
end)

local director = Director.new({cars = cars, remote = actions, config = Config, metric = metric,
    players = function() return #Players:GetPlayers() end,
    roots = function()
        local list = {}
        for _, p in pairs(profiles) do
            local r = liveRoot(p.player)
            if r then table.insert(list, r.Position) end
        end
        return list
    end})
-- Studio-only playtest hook (never created on live servers): wake or sleep a named public car,
-- e.g. StudioTestHook:Invoke("wake", "B02") from the command bar on the server, or set every
-- player's horn tier with StudioTestHook:Invoke("tier", 3).
if RunService:IsStudio() then
    local hook = Instance.new("BindableFunction")
    hook.Name = "StudioTestHook"
    hook.OnInvoke = function(command, name)
        if command == "tier" then
            -- Lets a Studio tester honk higher rows without saving up for horns. Studio saves go
            -- to their own data store (see ProfileStore), never the live one.
            local tier = math.clamp(tonumber(name) or 3, 1, #Book.Horns)
            for _, p in pairs(profiles) do
                p.tier = tier
                sync(p)
                if p.player.Character then task.spawn(equip, p, p.player.Character) end
            end
            return "tier " .. tier
        end
        if command == "coins" then
            -- Studio only: give every player coins to test the shop, e.g. Invoke("coins", 5000).
            local amount = math.clamp(math.floor(tonumber(name) or 1000), 0, 1e7)
            for _, p in pairs(profiles) do
                p.coins = p.coins + amount
                sync(p)
            end
            return "coins +" .. amount
        end
        for _, car in pairs(cars) do
            if car.model.Name == name and not car.owner and car.phase == "parked" then
                if command == "wake" and car.dormant then director.wake(car, now()); return "woke " .. name end
                if command == "sleep" and not car.dormant then director.sleep(car, now()); return "slept " .. name end
                -- "due": its life is due to move now (tests the hold while a player is near).
                if command == "due" and not car.dormant then car.sleepAt = now(); return "due " .. name end
                return name .. " unchanged"
            end
        end
        return "no parked public car named " .. tostring(name)
    end
    hook.Parent = script
end
local accum = 0
RunService.Heartbeat:Connect(function(dt)
    accum = accum + dt
    if accum < 1 / 30 then return end
    local step = accum
    accum = 0
    local t = now()
    -- A refill inserts a new model key. Finish traversing before changing the registry.
    local pending
    for _, car in pairs(cars) do
        if car.phase ~= "parked" and stepCar(car, t, step) then
            pending = pending or {}
            table.insert(pending, car)
        end
    end
    if pending then
        for _, car in ipairs(pending) do refill(car) end
    end
    director.step(t)
    for _, p in pairs(profiles) do
        if p.session and not p.gone and not p.frozen and not p.session.localOnly and t >= p.nextSave then
            p.nextSave = t + 35
            task.spawn(save,p,false)
        end
        if not p.frozen and p.nextPay and t >= p.nextPay then
            local seconds = 1 + math.floor(t - p.nextPay)
            p.nextPay = p.nextPay + seconds
            p.coins = p.coins + p.rate * seconds
            p.player:SetAttribute("HuntCoins", p.coins)
            mark(p, "first garage coin")
        end
    end
end)
lot.HornShop.Counter.Browse.Triggered:Connect(function(player)
    local p = profiles[player]
    if p and p.session and p.bay then send(p,"shop") end
end)
game:BindToClose(function()
    closing = true
    for player in pairs(profiles) do leave(player) end
    local deadline = os.clock() + 27
    while next(sessions) and os.clock() < deadline do task.wait(0.1) end
end)
Players.PlayerAdded:Connect(join)
Players.PlayerRemoving:Connect(leave)
for _, player in ipairs(Players:GetPlayers()) do join(player) end
