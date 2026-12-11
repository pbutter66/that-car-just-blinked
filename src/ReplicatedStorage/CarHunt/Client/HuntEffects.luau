local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local Effects = {}
-- Lamp colours for the two lamp tells: a blink (eyes shut) and a wrong-honk alarm.
local SHUT = Color3.fromRGB(38, 40, 46)
local ALARM = Color3.fromRGB(255, 150, 40)

function Effects.new(lot, player)
    local book=require(script.Parent.Parent.Shared.FieldGuide)
    local config=require(script.Parent.Parent.Shared.BlinkConfig)
    local self = {muted = false, reduced = false}
    local cache, shakes = {}, {}
    local folder = lot.ParkedCars
    local ringFolder = Instance.new("Folder")
    ringFolder.Name = "LocalHuntEffects"
    ringFolder.Parent = workspace
    local lastSound, lastSkitter = -math.huge, -math.huge
    local pings = {}
    local sounds = {}
    function self.setMuted(value)
        self.muted=value
        if value then for s in pairs(sounds) do if s.Parent then s:Stop() end end end
    end

    local function sound(parent, id, speed, volume, life)
        if self.muted then return end
        local s = Instance.new("Sound")
        s.SoundId = id
        s.PlaybackSpeed = speed
        s.Volume = volume
        s.RollOffMinDistance, s.RollOffMaxDistance = 12, 64
        s.Parent = parent
        sounds[s] = true
        s:Play()
        task.delay(life, function() sounds[s]=nil; if s.Parent then s:Stop(); s:Destroy() end end)
    end
    self.sound = sound

    function self.pulse(pos, who)
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not root or (root.Position - pos).Magnitude > 75 then return end
        local anchor = Instance.new("Part")
        anchor.Name = "HornRing"
        anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
        anchor.Transparency = 1
        anchor.Size = Vector3.one
        anchor.Position = pos - Vector3.new(0, 1.9, 0)
        anchor.Parent = ringFolder
        -- A flat annulus stays visible on asphalt with the sound muted.
        local ring = Instance.new("CylinderHandleAdornment")
        ring.Adornee = anchor
        ring.CFrame = CFrame.Angles(math.pi / 2, 0, 0)
        ring.Height = 0.12
        ring.Radius = 1.4
        ring.InnerRadius = 1.12
        ring.Color3 = Color3.fromRGB(255, 214, 108)
        ring.Transparency = 0.12
        ring.Parent = anchor
        if self.reduced then ring.Radius,ring.InnerRadius=4,3.6 end
        TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Radius = self.reduced and 4 or 10, InnerRadius = self.reduced and 3.6 or 9.65, Transparency = 1}):Play()
        local t = os.clock()
        if not self.muted and (who == player.UserId or t - lastSound > 0.22) then
            lastSound = t
            sound(anchor, "rbxassetid://9120386436", 1.25, 0.31, 0.36)
        end
        Debris:AddItem(anchor, 0.85)
    end

    function self.chime()
        sound(SoundService, "rbxasset://sounds/electronicpingshort.wav", 1.12, 0.22, 0.6)
        task.delay(0.12, function()
            sound(SoundService, "rbxasset://sounds/electronicpingshort.wav", 1.4, 0.17, 0.6)
        end)
    end
    -- kind: "wobble" (roll shake), "dip" (sinks a little, as under a landing bird) or "bump"
    -- (shoved along its length; dir is +1 or -1 in the car's own z).
    function self.nudge(model, kind, dir)
        if self.reduced then return end
        if model and model.PrimaryPart and not shakes[model] then
            shakes[model] = {start = os.clock(), home = model:GetPivot(), kind = kind or "wobble", dir = dir or 1}
        end
    end
    function self.wobble(model) self.nudge(model, "wobble") end
    -- A look-alike: a scene (cart, bird, wind) sets off a car's own clue once, at server time
    -- `at`, whether it is alive or not. A moving part alone is no proof: what made it move?
    function self.twitch(model, at)
        local e = model and cache[model]
        if e and e.cfg then e.twitchAt = at end
    end
    -- The lamp look-alike: the jolt makes the headlamps go dark once, at server time `at`, for
    -- exactly as long as a blink, living car or not.
    function self.flicker(model, at)
        local e = model and cache[model]
        if e then e.flickerAt = at end
    end
    function self.ping(model,finder,gui)
        if pings[model] then pings[model]:Destroy() end
        local tag=Instance.new("BillboardGui")
        tag.Name="FriendPing";tag.AlwaysOnTop=true;tag.Size=UDim2.fromOffset(160,38)
        tag.StudsOffsetWorldSpace=Vector3.new(0,8.5,0);tag.MaxDistance=110;tag.Adornee=model:FindFirstChild("Body")
        local label=Instance.new("TextLabel")
        label.Size=UDim2.fromScale(1,1);label.BackgroundColor3=Color3.fromRGB(31,74,65);label.TextColor3=Color3.fromRGB(255,234,170)
        label.TextWrapped=true;label.Font=Enum.Font.GothamBold;label.TextSize=13;label.Text=finder.." · Look here!"
        local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,9);corner.Parent=label
        label.Parent=tag;tag.Parent=gui;pings[model]=tag
        task.delay(3,function() if pings[model]==tag then pings[model]=nil;tag:Destroy() end end)
    end
    local function prepare(model)
        if cache[model] then return end
        local body=model:FindFirstChild("Body")
        local bits=model:FindFirstChild("CreatureFeatures")
        local kind=model:FindFirstChild("Kind")
        if not body or not bits or not kind then return end
        local entry={body=body, species=kind.Value, legs={}, moving={}, size=body.Size, lamps={},
            cfg=config.Species[kind.Value],
            wiper=model:FindFirstChild("RearWiper"),mount=model:FindFirstChild("WiperMount"),
            tap={},tapPivot=model:GetAttribute("TapPivot"),
            hinge=model:FindFirstChild("ShutterHinge") or model:FindFirstChild("SignHinge"),
            seed=math.abs(body.Position.X*.09 + body.Position.Z*.14)}
        for _, p in ipairs(bits:GetChildren()) do
            if p:GetAttribute("Stride") and p:GetAttribute("RestPose") then table.insert(entry.legs,p)
            elseif entry.species=="Stretch Limo" and p:GetAttribute("RestPose") then
                -- The limo's face and bow tie ride out with its nose when the middle stretches.
                table.insert(entry.moving,{part=p,rest=p:GetAttribute("RestPose")})
            end
        end
        for _, p in ipairs(model:GetChildren()) do
            if p:IsA("BasePart") and (p.Name=="Headlamp" or p.Name=="TailLamp" or p.Name=="TailAmber") then
                -- Remember each lamp's own colour on the part (locally), so a rebuild of this
                -- entry in the middle of a blink or an alarm never mistakes the effect for it.
                local color = p:GetAttribute("LampColor") or p.Color
                local material = p:GetAttribute("LampMaterial") or p.Material.Name
                p:SetAttribute("LampColor", color)
                p:SetAttribute("LampMaterial", material)
                table.insert(entry.lamps,{part=p,head=p.Name=="Headlamp",color=color,material=Enum.Material[material]})
            end
            -- The tapping wheel is several meshes (tyre, rim, cap): all of them move.
            if p:IsA("BasePart") and (p.Name=="TapWheel" or p.Name=="TapHub") then table.insert(entry.tap,p) end
            if p:IsA("BasePart") and p~=body then
                local rest=p:GetAttribute("BodyRest")
                if rest then
                    local n=p.Name
                    if entry.species=="Stretch Limo" or n=="Shutter" or n=="ShutterSlat"
                        or n=="ConeLeft" or n=="ConeRight" or n=="StopSign" or n=="StopBar" then
                        table.insert(entry.moving,{part=p,rest=rest})
                    end
                end
            end
        end
        cache[model]=entry
    end
    local function extraClue(e,amount)
        local cf=e.body.CFrame
        if e.species=="Stretch Limo" then
            e.body.Size=e.size+Vector3.new(0,0,amount*2.5)
        end
        local h=e.hinge and e.hinge:GetAttribute("BodyRest")
        for _,m in ipairs(e.moving) do
            local pose=book.cluePose(e.species,m.part.Name,m.rest,h,e.size.Z,amount)
            if pose then m.part.CFrame=cf*pose end
        end
    end
    local function setLamps(e, mode)
        for _, l in ipairs(e.lamps) do
            if mode == "shut" and l.head then
                l.part.Color, l.part.Material = SHUT, Enum.Material.SmoothPlastic
            elseif mode == "alarmOn" then
                l.part.Color, l.part.Material = ALARM, Enum.Material.Neon
            else
                l.part.Color, l.part.Material = l.color, l.material
            end
        end
    end
    -- A wrong honk: the car's lamps flash orange and it honks back for a moment.
    function self.alarm(model)
        if not model then return end
        local e = cache[model]
        local now = workspace:GetServerTimeNow()
        if e then e.alarmUntil = now + config.Honk.alarm end
        self.wobble(model)
        local body = model:FindFirstChild("Body")
        if not body then return end
        for i = 0, 5 do
            task.delay(i * 0.4, function()
                if body.Parent then sound(body, "rbxassetid://9120386436", i % 2 == 0 and 0.92 or 1.18, 0.27, 0.34) end
            end)
        end
    end
    for _, model in ipairs(folder:GetChildren()) do prepare(model) end
    local pending = {}
    folder.DescendantAdded:Connect(function(desc)
        -- Sounds and other effects parented into a car do not change its rig.
        if desc:IsA("Sound") or desc:IsA("Attachment") or desc:IsA("ParticleEmitter") then return end
        local model = desc
        while model and model.Parent ~= folder do model = model.Parent end
        if model and not pending[model] then
            pending[model] = true
            task.defer(function()
                local old = cache[model]
                pending[model], cache[model] = nil, nil
                if model.Parent == folder then prepare(model) end
                if old and cache[model] then cache[model].alarmUntil = old.alarmUntil end
            end)
        end
    end)
    folder.ChildRemoved:Connect(function(model) cache[model] = nil; shakes[model] = nil end)

    local roots = {}
    local function someoneNear(pos, radius)
        for _, r in ipairs(roots) do
            if (r - pos).Magnitude < radius then return true end
        end
        return false
    end
    function self.step(t)
        table.clear(roots)
        for _, pl in ipairs(Players:GetPlayers()) do
            local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
            if r then table.insert(roots, r.Position) end
        end
        -- A living car never starts a tell while this player looks straight at it: its middle near
        -- the centre of the screen (Config.Stare). It is caught from the corner of the eye.
        local camera, stare = workspace.CurrentCamera, config.Stare
        local function staredAt(pos)
            if not camera or not stare then return false end
            local sp, on = camera:WorldToViewportPoint(pos)
            if not on or sp.Z > stare.range then return false end
            local view = camera.ViewportSize
            -- Measured against the shorter side, so a phone held upright is not mostly frozen.
            return (Vector2.new(sp.X, sp.Y) - view / 2).Magnitude <= math.min(view.X, view.Y) * stare.radius
        end
        for model, entry in pairs(cache) do
            local state = model:GetAttribute("HuntState")
            if state ~= "hidden" then
                local parked = state == "parked"
                local practice = model:GetAttribute("OwnerId") ~= nil
                -- Only awake cars give clues. Dormant ones (and living ones spooked by a wrong
                -- honk) hold still; f = 1 is the rest pose.
                local awake = practice or model:GetAttribute("Dormant") == false
                local spooked = (model:GetAttribute("SpookedUntil") or 0) > t
                local f = 1
                if parked and awake and not spooked then
                    if practice then
                        f = config.window(t, entry.seed, config.Practice.every, config.Practice.lasts) or 1
                    elseif entry.cfg then
                        local clue = entry.cfg.clue
                        local w = config.window(t, entry.seed, clue.every, clue.lasts)
                        if w and clue.shy and someoneNear(entry.body.Position, clue.shy) then w = nil end
                        -- Decided as the clue starts: one that starts while watched is skipped whole.
                        if not w then
                            entry.inClue = false
                        else
                            if not entry.inClue then entry.inClue, entry.clueHeld = true, staredAt(entry.body.Position) end
                            if entry.clueHeld then w = nil end
                        end
                        f = w or 1
                    end
                end
                -- A look-alike set off by a scene plays the same clue once, living or not.
                if parked and entry.twitchAt and entry.cfg then
                    local tf = (t - entry.twitchAt) / entry.cfg.clue.lasts
                    if tf >= 1 then entry.twitchAt = nil elseif tf >= 0 then f = tf end
                end
                local lamp = "normal"
                if entry.alarmUntil and t < entry.alarmUntil then
                    lamp = math.floor((entry.alarmUntil - t) / 0.2) % 2 == 0 and "alarmOn" or "normal"
                elseif parked and awake and not spooked then
                    local every = practice and config.Practice.blinkEvery or (entry.cfg and entry.cfg.blink.every)
                    local b = every and config.window(t, entry.seed + 3.7, every, config.Blink.lasts)
                    if not b then
                        entry.inBlink = false
                    elseif not practice then
                        if not entry.inBlink then entry.inBlink, entry.blinkHeld = true, staredAt(entry.body.Position) end
                        if entry.blinkHeld then b = nil end
                    end
                    if b then lamp = "shut" end
                end
                if parked and entry.flickerAt and not (entry.alarmUntil and t < entry.alarmUntil) then
                    local ff = (t - entry.flickerAt) / config.Blink.lasts
                    if ff >= 1 then entry.flickerAt = nil elseif ff >= 0 then lamp = "shut" end
                end
                if lamp ~= entry.lamp then setLamps(entry, lamp); entry.lamp = lamp end
                local pose = model:GetAttribute("ChasePose")
                local wave=math.sin(math.pi*f)^2
                local amount=parked and wave or (state=="hiding" and 0 or 1)
                if state == "chase" and entry.species == "Yawn Van" then
                    amount = pose == "yawn" and 1 or (pose == "doze" and 0.55 or 0.15)
                elseif state == "chase" and entry.species == "Cone Crab" then
                    amount = 0.5 + 0.5 * math.sin(t * 14)
                elseif state == "chase" and entry.species == "Stretch Limo" then
                    -- The server sets how far the limo is stretched as it drives.
                    amount = model:GetAttribute("Stretch") or 1
                elseif state == "chase" and entry.species == "Busipede" then
                    -- Its stop sign swings out (the rest pose, 0) only while it stands at a
                    -- stop, which is when it can be caught; it folds in again to drive.
                    local goal = pose == "stop" and 0 or 1
                    local step = math.clamp(t - (entry.signT or t), 0, 0.1) * 5
                    entry.sign = (entry.sign or 1) + math.clamp(goal - (entry.sign or 1), -step, step)
                    entry.signT = t
                    amount = entry.sign
                end
                if #entry.moving>0 and (not parked or entry.lastAmount~=amount or entry.lastState~=state) then
                    extraClue(entry,amount)
                end
                entry.lastAmount,entry.lastState=amount,state
                if state=="chase" and not self.muted and t-lastSkitter>.40 then
                    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                    if root and (root.Position-entry.body.Position).Magnitude<36 then
                        lastSkitter=t
                        sound(entry.body,"rbxasset://sounds/action_footsteps_plastic.mp3",1.55,0.12,0.18)
                    end
                end
                if entry.wiper and entry.mount then
                    local rest = entry.wiper:GetAttribute("HingeRest")
                    if rest then
                        local angle = math.rad(58) * math.sin(2 * math.pi * f) * math.sin(math.pi * f)
                        if not parked then
                            local ends = model:GetAttribute("EndsAt") or t
                            local fold = math.clamp((t - ends + 8.55) / 0.34, 0, 1)
                            angle = angle + (math.rad(-76) - angle) * fold
                        end
                        entry.wiper.CFrame = entry.mount.CFrame * CFrame.Angles(0, 0, angle) * rest
                    end
                end
                if #entry.tap > 0 then
                    local lift = parked and math.sin(math.pi * 2 * f)^2 or 0
                    for _, part in ipairs(entry.tap) do
                        local rest = part:GetAttribute("BodyRest")
                        if rest then
                            -- Tip about the axle's middle, so the layers of the wheel stay together.
                            local pivot = entry.tapPivot or rest.Position
                            part.CFrame = entry.body.CFrame * CFrame.new(pivot + Vector3.new(0, lift * 0.88, 0))
                                * CFrame.Angles(0, 0, lift * 0.17) * CFrame.new(-pivot) * rest
                        end
                    end
                end
                if state == "chase" or state == "reveal" or state == "caught" then
                    local still = pose == "doze" or pose == "yawn" or pose == "trip" or pose == "cornered" or pose == "stop"
                    local pace = pose == "tired" and 6 or (pose == "dash" and 19 or (pose == "backing" and -9 or 13))
                    for _, part in ipairs(entry.legs) do
                        local stride = (state == "chase" and not still) and math.sin(t * pace) * part:GetAttribute("Stride") or 0
                        local rest = part:GetAttribute("RestPose")
                        if entry.species == "Stretch Limo" then rest = book.cluePose(entry.species, part.Name, rest, nil, entry.size.Z, entry.lastAmount or 1) or rest end
                        part.CFrame = entry.body.CFrame * rest
                            * CFrame.new(0, math.max(0, stride) * 0.43, stride * 0.49)
                    end
                end
            end
        end
        local clock = os.clock()
        for model, data in pairs(shakes) do
            local f = math.min((clock - data.start) / (data.kind == "wobble" and 0.38 or 0.5), 1)
            if model.Parent and model:GetAttribute("HuntState")=="parked" and (model:GetPivot().Position-data.home.Position).Magnitude<1 then
                local bump = math.sin(f * math.pi)
                if data.kind == "dip" then
                    model:PivotTo(data.home * CFrame.new(0, -0.16 * bump, 0) * CFrame.Angles(0, 0, 0.02 * math.sin(f * math.pi * 3) * (1 - f)))
                elseif data.kind == "bump" then
                    model:PivotTo(data.home * CFrame.new(0, 0, data.dir * 0.3 * bump) * CFrame.Angles(data.dir * -0.035 * math.sin(f * math.pi * 3) * (1 - f), 0, 0))
                else
                    model:PivotTo(data.home * CFrame.Angles(0, 0, math.sin(f * math.pi * 4) * (1 - f) * 0.05))
                end
            end
            if f == 1 then
                if model.Parent and model:GetAttribute("HuntState")=="parked" then model:PivotTo(data.home) end
                shakes[model] = nil
            end
        end
    end
    return self
end
return Effects
