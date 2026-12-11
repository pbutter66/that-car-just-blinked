local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
-- The HUD is built in Studio: StarterGui.HuntGui (copied into PlayerGui once; ResetOnSpawn off).
-- This script finds its parts by name, so move, restyle or resize them freely in the editor.
local gui = player:WaitForChild("PlayerGui"):WaitForChild("HuntGui")
local CarHunt = ReplicatedStorage:WaitForChild("CarHunt")
local Shared, Client = CarHunt:WaitForChild("Shared"), CarHunt:WaitForChild("Client")
local lot = workspace:WaitForChild("CarBlinkedLot")
-- Hidden creature meshes cost most of the lot's drawing time; shrink them while they're invisible.
require(Client:WaitForChild("HiddenMeshes")).watch(lot)
local cars = lot:WaitForChild("ParkedCars")
local garages = lot:WaitForChild("Garages")
local remote = CarHunt:WaitForChild("Remotes"):WaitForChild("HuntAction")
local book = require(Shared:WaitForChild("FieldGuide"))
local hud = require(Client:WaitForChild("HuntHud")).new(gui)
local effects = require(Client:WaitForChild("HuntEffects")).new(lot, player)
local ambient = require(Client:WaitForChild("HuntAmbient")).new(lot, effects)
local seeThrough = require(Client:WaitForChild("HuntSeeThrough")).new(lot)
-- Cube bursts, floating cubes and flying coins. Its screen pieces are StarterGui.FxGui.
local fx = require(Client:WaitForChild("HuntFX")).new(effects, hud, player:WaitForChild("PlayerGui"):WaitForChild("FxGui"), player)
local lastCatchAt = 0
local config = require(Shared:WaitForChild("BlinkConfig"))
local TowReel = require(Shared:WaitForChild("TowReel"))
local menus = require(Client:WaitForChild("Menus")).new(gui,book,player,function(tier) remote:FireServer("buy",tier) end,
    function(key) remote:FireServer("boost", key) end)
local mouse = player:GetMouse()
-- Touch layout (HONK above the jump button, "Tap" wording, no H key badge). PreferredInput is the
-- device's main input; it also switches if a tablet player picks up a keyboard or mouse, and it
-- reads Touch in Studio's device emulator, where a mouse is always present too.
local function prefersTouch()
    local ok, preferred = pcall(function() return Input.PreferredInput end)
    if ok and preferred then return preferred == Enum.PreferredInput.Touch end
    return Input.TouchEnabled and not Input.MouseEnabled
end
local touch = prefersTouch()
pcall(function()
    Input:GetPropertyChangedSignal("PreferredInput"):Connect(function() touch = prefersTouch() end)
end)
local selected, chase
local nextHonk, hintUntil, hintText = 0, 0, ""
local lastText, lastActive
local lastSize = Vector2.zero
local nextTouchLayout = 0
local lastTouch
local arrival = -1
-- The arrival view is armed by each arrival or respawn. Its time limit starts at the first rendered
-- frame that knows the new arrival, so a slow first load or a window in the background can't use
-- it up before the avatar is even there.
local viewArmed, viewFrom = false, nil
local walkOut -- the EntrySpawn CFrame of the last arrival, until the player walks out of the garage

local outline = Instance.new("Highlight")
outline.Name = "AimedCar"
outline.DepthMode = Enum.HighlightDepthMode.Occluded
outline.FillTransparency = 1
outline.OutlineColor = Color3.fromRGB(255, 220, 123)
outline.Enabled = false
outline.Parent = lot

-- The label over the selected car: HuntGui.SelectedCar (a BillboardGui) and its Label.
local badge = gui:WaitForChild("SelectedCar")
local name = badge:WaitForChild("Label")
badge.Enabled = false

local function valid(car)
    return car and car.Parent == cars and car:FindFirstChild("Body")
        and car:GetAttribute("HuntState") ~= "hiding" and car:GetAttribute("HuntState") ~= "hidden" and car:GetAttribute("HuntState") ~= "caught"
end
local function fromPart(part)
    while part and part.Parent ~= cars do part = part.Parent end
    if valid(part) then return part end
end
local function cast(camera, point, params)
    local ray = camera:ViewportPointToRay(point.X, point.Y)
    return workspace:Raycast(ray.Origin, ray.Direction * 180, params)
end

local function aim(point)
    local camera = workspace.CurrentCamera
    if not camera then return nil end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = player.Character and {player.Character} or {}
    local hit = cast(camera, point, params)
    local direct = hit and fromPart(hit.Instance)
    if direct then return direct end
    local best, bestScore
    local tolerance = touch and 24 or 12
    for _, model in ipairs(cars:GetChildren()) do
        if valid(model) then
            local screen, on = camera:WorldToViewportPoint(model.Body.Position)
            local offset = Vector2.new(screen.X, screen.Y) - point
            if on and offset.Magnitude <= tolerance and (not bestScore or offset.Magnitude < bestScore) then
                local delta = model.Body.Position - camera.CFrame.Position
                local obstruction = workspace:Raycast(camera.CFrame.Position, delta, params)
                if obstruction and fromPart(obstruction.Instance) == model then
                    best, bestScore = model, offset.Magnitude
                end
            end
        end
    end
    return best
end

local function message(text, seconds)
    hintText, hintUntil = text, os.clock() + (seconds or 2.5)
end
-- Tow reel (Row A and the practice car). reel is this player's hook on a car. It is simulated
-- here as well as on the server, so the gauge answers the button at once; the server decides.
local reel, pinned, hookQueued
-- True when the current press on the HONK button was used for reeling: its release must not then
-- count as a honk, which would replace the catch or snapped-cable message.
local reelPress = false
local function reelProfile(car)
    if not car or not car.Parent then return nil end
    local kind = car:FindFirstChild("Kind")
    local key = car:GetAttribute("OwnerId") and "Practice" or (kind and kind.Value)
    return key and config.Reel.profiles[key] or nil
end
local function setHold(on)
    if not reel or reel.hold == on then return end
    reel.hold = on
    remote:FireServer("reel", on)
end
-- Plant the player's feet while reeling, and give them back afterwards.
local function pin(on)
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if on and hum and not pinned then
        pinned = {hum, hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate}
        hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate = 0, 0, 0, false
    elseif not on and pinned then
        local h = pinned[1]
        if h.Parent then h.WalkSpeed, h.JumpPower, h.JumpHeight, h.AutoRotate = pinned[2], pinned[3], pinned[4], pinned[5] end
        pinned = nil
    end
end
local function endReel()
    reel = nil
    pin(false)
    hud.reel(nil)
end
-- While chasing a towable car the HONK button throws the hook. True if it took the press.
local function throwHook()
    if not chase or not reelProfile(chase) then return false end
    local state = chase:GetAttribute("HuntState")
    if reel or (state ~= "chase" and state ~= "reveal") then return true end
    -- Pressed before the car has bolted: remember it and throw as soon as the hook is allowed.
    if state == "reveal" or workspace:GetServerTimeNow() < (chase:GetAttribute("HookFrom") or 0) then
        hookQueued = chase
        return true
    end
    if os.clock() < nextHonk then return true end
    hookQueued = nil
    nextHonk = os.clock() + config.Reel.cooldown
    remote:FireServer("hook", chase)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if root then effects.sound(root, "rbxasset://sounds/action_jump_land.mp3", 1.8, 0.35, 0.3) end
    return true
end
local function honk(target)
    if os.clock() < nextHonk then return end
    nextHonk = os.clock() + 1
    remote:FireServer("honk", target)
end
local function manualHonk()
    if chase or menus.isOpen() then return end
    if not valid(selected) then message("Select a parked car first.",2);return end
    honk(selected)
end
local function selectCar(target)
    if menus.isOpen() or chase then return end
    selected=target
    if selected then message("Car selected. Press HONK.",2) end
end
Input.TouchTapInWorld:Connect(function(position, processed)
    if processed then return end
    touch=true
    selectCar(aim(position))
end)
Input.InputBegan:Connect(function(input, processed)
    if processed or Input:GetFocusedTextBox() then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        touch=false
        if reel then setHold(true); return end
        selectCar(fromPart(mouse.Target) or aim(Input:GetMouseLocation()))
    elseif input.KeyCode == Enum.KeyCode.H or input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.ButtonR2 then
        if reel then setHold(true) elseif not throwHook() then manualHonk() end
    elseif input.KeyCode == Enum.KeyCode.ButtonX and workspace.CurrentCamera then
        selectCar(aim(workspace.CurrentCamera.ViewportSize/2))
    elseif input.KeyCode == Enum.KeyCode.Escape then menus.close() end
end)
hud.honk.Activated:Connect(function()
    if reelPress then reelPress = false; return end
    if reel then return end
    if not throwHook() then manualHonk() end
end)
-- Holding the REEL button (or H, the mouse button, or R2) reels; letting go eases the cable.
local function pressed(input)
    return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end
hud.honk.InputBegan:Connect(function(input)
    if not pressed(input) then return end
    reelPress = reel ~= nil
    if reel then
        reel.touch = input.UserInputType == Enum.UserInputType.Touch and input or nil
        setHold(true)
    end
end)
hud.honk.InputEnded:Connect(function(input)
    if reel and pressed(input) then setHold(false) end
end)
Input.InputEnded:Connect(function(input)
    if not reel then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input == reel.touch or input.KeyCode == Enum.KeyCode.H
        or input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.ButtonR2 then
        setHold(false)
    end
end)
hud.ping.Activated:Connect(function() if valid(selected) then remote:FireServer("ping",selected) end end)
hud.book.Activated:Connect(function() menus.show("Book") end)
local function openGarage()
    if menus.show("Garage") and player:GetAttribute("HuntTrained") then remote:FireServer("garageViewed") end
end
hud.garage.Activated:Connect(openGarage)
hud.seeGarage.Activated:Connect(function()
    hud.dismissCatch()
    openGarage()
end)
hud.shop.Activated:Connect(function() menus.show("Shop") end)
hud.effects.Activated:Connect(function()
    effects.reduced=not effects.reduced
    hud.effects.Text=effects.reduced and "FX: low" or "FX: full"
    hud.icon(hud.effects, "Fx", effects.reduced)
end)
hud.sound.Activated:Connect(function()
    effects.setMuted(not effects.muted)
    hud.sound.Text = effects.muted and "Muted" or "Sound on"
    hud.icon(hud.sound, effects.muted and "SoundOff" or "SoundOn")
end)

-- Row C: why the last touch did not count, shown in the chase bar for a moment.
local ruleText, ruleUntil = nil, 0
local replies = {
    aim = "Aim at a parked car and honk.",
    range = "Too far! Walk closer and honk again.",
    private = "That practice car belongs to another garage.",
    already = "Keep running! Touch the moving car.",
    busy = "Someone else found this car first.",
    decoy = "Wrong car! That one's just parked. Horn jammed 3s.",
    moved = "Just missed! Its life jumped to another car.",
    jammed = "Horn jammed! Wait a moment.",
    practice = "Try the wagging wiper outside your garage first.",
    tier = "This car needs a louder horn.",
}
-- A wrong honk names what really moved the car, so new players learn what does not count.
local blame = {
    bird = "Wrong car! A bird bumped it. Horn jammed 3s.",
    cart = "Wrong car! A cart bumped it. Horn jammed 3s.",
    gust = "Wrong car! The wind rocked it. Horn jammed 3s.",
    spook = "Wrong car! Its alarm froze a living car. Jammed 3s.",
}
-- Until the first public catch the tips also say where to look and what to ignore.
local firstTips = {"Find the living car in Row A. Which one moves by itself?",
    "Birds, carts and wind rock cars and flicker lamps. Ignore those.",
    "Living cars blink their headlights or wiggle a part.",
    "Living cars freeze when watched. Use the corner of your eye."}
local tips = {"Watch the parked cars. Which one moves?", "If nothing made it move, it's alive.",
    "Living cars sometimes blink their headlights.", "Living cars freeze when watched. Use the corner of your eye.",
    "A bump can jog a wiper too. Did something touch it?",
    "A bump can flicker the headlights. What touched it?"}
remote.OnClientEvent:Connect(function(kind, a, b, c, d, e, f)
    if kind == "pulse" then effects.pulse(a, b); fx.honk(a, b == player.UserId)
    elseif kind == "wobble" then effects.wobble(a)
    elseif kind == "alarm" then effects.alarm(a)
    elseif kind == "ambient" then ambient.play(a, b, c, d)
    elseif kind == "ping" then
        if a and a.Parent==cars then effects.ping(a,b,gui) end
    elseif kind == "signUnlocked" then
        hud.unlock()
    elseif kind == "upgrade" then menus.close();effects.chime();fx.upgrade();message(a.." equipped. Try Row "..b.."!",5)
    elseif kind == "boost" then
        -- a: the upgrade's key, b: its new level. The shop stays open for the next purchase.
        local u = book.UpgradeByKey[a]
        effects.chime()
        fx.upgrade()
        if u then message(string.format("%s level %d!  %s", u.name, b, book.upgradeText(u, b)), 3.5) end
    elseif kind == "shop" then menus.show("Shop")
    elseif kind == "hint" then message(a)
    elseif kind == "hooked" then
        -- a: the car, b: server time the hook landed, c: its surge schedule, d: profile name.
        if a == chase and config.Reel.profiles[d] then
            local cfg = config.Reel.profiles[d]
            reel = {car = a, start = b, cfg = cfg, hold = false, last = workspace:GetServerTimeNow(), phase = 0,
                state = TowReel.new(config.Reel, cfg, c)}
            pin(true)
            local body = a:FindFirstChild("Body")
            if body then effects.sound(body, "rbxasset://sounds/action_jump_land.mp3", 1.2, 0.6, 0.4) end
            -- Still holding the key or button that threw it: start reeling straight away.
            if Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then reelPress = true end
            if Input:IsKeyDown(Enum.KeyCode.H) or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then setHold(true) end
        end
    elseif kind == "hookMiss" then
        message(a, 1.6)
        -- During a chase the banner shows the reason too (the limo's nose, a bus on the move...).
        ruleText, ruleUntil = a, os.clock() + 1.8
    elseif kind == "shove" then
        -- A Row C car shoved this player aside: a touch that does not count.
        ruleText, ruleUntil = b, os.clock() + 1.8
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local attach = root and root:FindFirstChild("RootAttachment")
        if attach and typeof(a) == "Vector3" then
            local push = Instance.new("LinearVelocity")
            push.Attachment0 = attach
            push.MaxForce = 1e5
            push.VectorVelocity = a * 34 + Vector3.new(0, 12, 0)
            push.Parent = root
            task.delay(0.2, function() push:Destroy() end)
        end
        local body = chase and chase:FindFirstChild("Body")
        if body then effects.sound(body, "rbxassetid://9120386436", 1.25, 0.3, 0.35) end
    elseif kind == "result" then
        if a == "reveal" then
            chase = b
            selected = nil
            hintUntil = 0
            local gem = b and b:FindFirstChild("Gem")
            fx.reveal(b, gem and gem.Color)
        elseif a == "busy" and b and b:GetAttribute("Finder") then
            message(b:GetAttribute("Finder") .. " found this one first.")
        elseif a=="tier" and b then
            local row=b.Name:sub(1,1);local h=book.Horns[row=="C" and 3 or 2]
            message(h.name.." needed for Row "..row..".",3)
        elseif a == "decoy" then message(blame[c] or replies.decoy, 3.5)
        elseif replies[a] then message(replies[a]) end
    elseif kind == "catch" then
        local practice = chase ~= nil and chase.Name:match("^Practice") ~= nil
        -- The burst comes out of the car (or the player, if the car is already gone).
        local body = chase and chase:FindFirstChild("Body")
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local at = (body and body.Position) or (root and root.Position)
        if at then
            fx.catch(at)
            fx.flyCoins(math.clamp(math.floor((e or 15) / 10), 6, 16), fx.screenPoint(at))
        end
        fx.popup("+" .. hud.short(e or 15), true)
        lastCatchAt = os.clock()
        chase, selected = nil, nil
        endReel()
        effects.chime()
        local bay = player:GetAttribute("HuntBay") or 1
        menus.close()
        hud.caught(a, b, c, d, bay, menus.model(a), e, f)
        if practice then
            message("Nice! Now find a living car in Row A, by your garage.", 6)
        elseif (player:GetAttribute("HuntTier") or 1)==1 and a=="Sneaker Sedan" then
            message("Next: " .. book.Horns[2].name .. " · " .. book.Horns[2].price .. " coins. Look for a van in Row B.",5)
        elseif f then message("Towed to your garage! Watch for the next clue.",4)
        else message("Catch logged in your book. Watch for the next clue.",4) end
    elseif kind == "miss" then
        chase, selected = nil, nil
        endReel()
        message(a, 3)
    end
end)

local function updateWallet()
    hud.wallet(player:GetAttribute("HuntCoins") or 0, player:GetAttribute("HuntRate") or 0,
        player:GetAttribute("HuntBay") or 0, book.Horns[(player:GetAttribute("HuntTier") or 1)+1])
    local streak = player:GetAttribute("HuntIdStreak") or 0
    hud.streak(streak, config.multiplier(streak))
    local found = 0
    for i in ipairs(book.Species) do
        if (player:GetAttribute("HuntOwned" .. i) or 0) > 0 then found = found + 1 end
    end
    hud.collection(found, #book.Species)
    menus.refresh()
end
-- Garage income (paid every second) shows as a small "+N" beside the coin counter.
local lastCoins = player:GetAttribute("HuntCoins")
player:GetAttributeChangedSignal("HuntCoins"):Connect(function()
    local now = player:GetAttribute("HuntCoins") or 0
    local gained = lastCoins and now - lastCoins or 0
    lastCoins = now
    if gained > 0 and os.clock() - lastCatchAt > 1.2 then fx.popup("+" .. hud.short(gained), false) end
end)
for _, attr in ipairs({"HuntIdStreak","HuntCoins","HuntRate","HuntBay","HuntTier","HuntSave","HuntStreak","HuntSpotted","HuntChallenge","HuntStand1","HuntStand2","HuntStand3","HuntOwned1","HuntOwned2","HuntOwned3","HuntOwned4","HuntOwned5","HuntOwned6","HuntUpLuck","HuntUpPolish","HuntUpShoes"}) do
    player:GetAttributeChangedSignal(attr):Connect(updateWallet)
end
updateWallet()

local function prepareView()
    viewArmed, viewFrom = true, nil
    walkOut = nil
end
player:GetAttributeChangedSignal("HuntArrival"):Connect(prepareView)
player.CharacterAdded:Connect(function() chase, selected = nil, nil; endReel(); prepareView() end)

-- Tow cables: from the hooking player's hand to the side of the car facing them. A cable sags
-- when it is slack, pulls straight when tight and turns red while the car surges.
local cables = {}
local down, side = Vector3.new(0, -1, 0), Vector3.new(1, 0, 0)
local function stepCables()
    for model, c in pairs(cables) do
        if not model.Parent or not model:GetAttribute("HookedBy") or not c.a0.Parent then
            c.beam:Destroy(); c.a0:Destroy(); c.a1:Destroy()
            cables[model] = nil
        end
    end
    for _, model in ipairs(cars:GetChildren()) do
        local id = model:GetAttribute("HookedBy")
        local body = model:FindFirstChild("Body")
        local c = cables[model]
        if id and body and not c then
            local who = Players:GetPlayerByUserId(id)
            local char = who and who.Character
            local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm") or char:FindFirstChild("HumanoidRootPart"))
            if hand then
                local a0 = Instance.new("Attachment"); a0.Name = "TowGrip"; a0.Parent = hand
                local a1 = Instance.new("Attachment"); a1.Name = "TowHook"; a1.Parent = body
                local beam = Instance.new("Beam")
                beam.Name = "TowCable"
                beam.Attachment0, beam.Attachment1 = a0, a1
                beam.Width0, beam.Width1 = 0.28, 0.28
                beam.Segments = 14
                beam.FaceCamera = true
                beam.LightInfluence = 0
                beam.Transparency = NumberSequence.new(0)
                beam.Parent = body
                c = {beam = beam, a0 = a0, a1 = a1, hand = hand}
                cables[model] = c
            end
        end
        if id and body and c then
            local grip = c.hand:FindFirstChild("RightGripAttachment")
            local from = grip and grip.WorldPosition or c.hand.Position
            -- Attachment X axes point down at the hand and up at the car, so both curve
            -- handles hang below the line: a slack cable droops.
            c.a0.WorldCFrame = CFrame.fromMatrix(from, down, side)
            local o = body.CFrame:PointToObjectSpace(from)
            local half = body.Size / 2
            local hookAt = body.CFrame:PointToWorldSpace(Vector3.new(math.clamp(o.X, -half.X, half.X), 0, math.clamp(o.Z, -half.Z, half.Z)))
            c.a1.WorldCFrame = CFrame.fromMatrix(hookAt, -down, side)
            local tension = (reel and reel.car == model) and reel.state.tension or (model:GetAttribute("ReelTension") or 50)
            local sag = math.clamp(1 - tension / 45, 0, 1) * 3.2
            c.beam.CurveSize0, c.beam.CurveSize1 = sag, sag
            local surging = (reel and reel.car == model and reel.phase == 2) or model:GetAttribute("ReelPhase") == 2
            -- A bright tow strap: easy to see on dark asphalt and grey cars.
            c.beam.Color = ColorSequence.new(surging and Color3.fromRGB(226, 70, 52) or Color3.fromRGB(255, 196, 58))
        end
    end
end
prepareView()

-- The default (Classic) camera keeps its own zoom distance, so setting camera.CFrame only turns
-- it. setZoom moves that distance: it narrows the player's zoom range to one value for a moment
-- (eased over `seconds`), then hands the range back, which leaves the camera at that distance.
-- Distances live in BlinkConfig.Camera.
local zoomRange, zoomTicket = nil, 0
local function setZoom(target, seconds)
    zoomTicket = zoomTicket + 1
    local ticket = zoomTicket
    zoomRange = zoomRange or {player.CameraMinZoomDistance, player.CameraMaxZoomDistance}
    local lo, hi = zoomRange[1], zoomRange[2]
    target = math.clamp(target, lo, hi)
    local camera = workspace.CurrentCamera
    local from = camera and math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, lo, hi) or target
    task.spawn(function()
        local start = os.clock()
        while true do
            local a = seconds > 0 and math.min((os.clock() - start) / seconds, 1) or 1
            local d = from + (target - from) * (1 - (1 - a) ^ 2)
            -- Widen first so Min never exceeds Max, then pin both to d.
            player.CameraMaxZoomDistance = hi
            player.CameraMinZoomDistance = d
            player.CameraMaxZoomDistance = d
            if a >= 1 then break end
            RunService.RenderStepped:Wait()
            if ticket ~= zoomTicket then return end
        end
        task.wait(0.15)
        if ticket ~= zoomTicket then return end
        player.CameraMaxZoomDistance = hi
        player.CameraMinZoomDistance = lo
        zoomRange = nil
    end)
end

-- After an arrival, once the player has walked out of the garage mouth, ease to the roomier
-- walk-out zoom for spotting, unless they zoomed in or out themselves.
local function settleZoom(camera)
    if not walkOut then return end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root or walkOut:PointToObjectSpace(root.Position).Z > -config.Camera.walkOutDistance then return end
    walkOut = nil
    local zoom = (camera.CFrame.Position - camera.Focus.Position).Magnitude
    if math.abs(zoom - config.Camera.arrivalZoom) < 1 then
        setZoom(config.Camera.walkOutZoom, config.Camera.walkOutEase)
    end
end

local function faceCar(camera)
    local serial = player:GetAttribute("HuntArrival") or 0
    if not viewArmed or serial <= 0 or serial == arrival then return end
    viewFrom = viewFrom or os.clock()
    if os.clock() - viewFrom > config.Camera.arrivalWindow then viewArmed = false; return end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local bay = garages:FindFirstChild(string.format("Garage%02d", player:GetAttribute("HuntBay") or 0))
    if not root or not bay or not camera.CameraSubject then return end
    local spawn = bay:FindFirstChild("EntrySpawn")
    if not spawn or (root.Position - spawn.Position).Magnitude > 12 then return end
    -- Only the direction matters (the camera keeps its zoom distance): an over-the-shoulder look
    -- from the right, so the practice car sits beside the avatar instead of behind it.
    local eye = spawn.CFrame:PointToWorldSpace(Vector3.new(12, 7.4, 5.3))
    local focus = spawn.CFrame:PointToWorldSpace(Vector3.new(0, 3.3, -13.5))
    camera.CFrame, camera.Focus = CFrame.lookAt(eye, focus), CFrame.new(focus)
    arrival, viewArmed = serial, false
    -- Pull in from the default 12.5 studs, which sat under the door housing.
    setZoom(config.Camera.arrivalZoom, 0)
    walkOut = spawn.CFrame
end

local function nearPractice()
    if player:GetAttribute("HuntTrained") then return false end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local practice = cars:FindFirstChild(string.format("PracticeGarage%02d", player:GetAttribute("HuntBay") or 0))
    local body = practice and practice:FindFirstChild("Body")
    return root and body and (body.Position - root.Position).Magnitude < 9
end

RunService:BindToRenderStep("CarBlinkHuntView", Enum.RenderPriority.Camera.Value + 1, function()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local t = os.clock()
    local gameTime = workspace:GetServerTimeNow()
    if camera.ViewportSize ~= lastSize then
        lastSize = camera.ViewportSize
        hud.layout(lastSize)
        menus.layout(lastSize)
    end
    if touch and t>=nextTouchLayout then
        nextTouchLayout=t+.25
        local controls=gui.Parent:FindFirstChild("TouchGui")
        local jump=controls and controls:FindFirstChild("JumpButton",true)
        if jump and jump:IsA("GuiObject") and jump.Visible and jump.AbsoluteSize.Y>0 then
            hud.liftAbove(jump)
        end
    end
    if touch ~= lastTouch then lastTouch = touch; hud.setTouch(touch) end
    faceCar(camera)
    settleZoom(camera)
    seeThrough.step(camera)
    effects.step(gameTime)
    ambient.step(gameTime)
    stepCables()
    if hookQueued and (hookQueued ~= chase or reel or not hookQueued.Parent) then hookQueued = nil end
    if hookQueued and hookQueued:GetAttribute("HuntState") == "chase"
        and workspace:GetServerTimeNow() >= (hookQueued:GetAttribute("HookFrom") or 0) then
        throwHook()
    end
    if reel and (not valid(reel.car) or reel.car ~= chase) then endReel() end
    local reelInfo
    if reel then
        local s = reel.state
        local dt = math.clamp(gameTime - reel.last, 0, 0.1)
        reel.last = gameTime
        s.time = math.max(0, gameTime - reel.start - dt)
        TowReel.step(s, dt, reel.hold, 0)
        -- Follow the server, which has the final say, without jumping.
        local k = math.min(1, dt * 4)
        local st, sp = reel.car:GetAttribute("ReelTension"), reel.car:GetAttribute("ReelProgress")
        if st then s.tension = s.tension + (st - s.tension) * k end
        if sp then s.progress = s.progress + (sp - s.progress) * k end
        local ph = TowReel.phase(s, s.time)
        local body = reel.car:FindFirstChild("Body")
        if ph ~= reel.phase then
            if ph == 1 and body then effects.sound(body, "rbxassetid://9120386436", 0.55, 0.4, 0.6) end
            reel.phase = ph
        end
        local g = reel.cfg.green
        local how = touch and "HOLD REEL" or "HOLD H or click"
        local line
        if ph == 1 then line = "It's revving! LET GO!"
        elseif ph == 2 then line = reel.hold and "LET GO or it snaps!" or "Let it pull, then hold again."
        elseif s.tension > g[2] then line = "Too tight! Let go a moment."
        elseif reel.hold and s.tension >= g[1] then line = "Reeling it in..."
        else line = how .. " to reel it in!" end
        reelInfo = {tension = s.tension, progress = s.progress, green = g, phase = ph, noSnap = reel.cfg.noSnap, text = line}
        -- Face the car while reeling.
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if root and body then
            local look = Vector3.new(body.Position.X, root.Position.Y, body.Position.Z)
            if (look - root.Position).Magnitude > 0.5 then root.CFrame = CFrame.lookAt(root.Position, look) end
        end
    end
    hud.reel(reelInfo)
    if selected and not valid(selected) then selected = nil end
    hud.ping.Visible = (valid(selected) and not chase and not menus.isOpen()) == true
    local towable = chase ~= nil and valid(chase) and reelProfile(chase) ~= nil
    hud.honk.Visible = (not chase or towable) and not menus.isOpen()
    hud.honk.Text = reel and "REEL" or (towable and "HOOK" or "HONK")
    hud.icon(hud.honk, reel and "Reel" or (towable and "Hook" or "Honk"))
    local target = valid(chase) and chase or selected
    -- Until the tutorial is done, the practice car wears its label even before it is selected:
    -- from the garage door the avatar can hide most of it, but not the label above its roof.
    local guide
    if not target and not player:GetAttribute("HuntTrained") then
        local practice = cars:FindFirstChild(string.format("PracticeGarage%02d", player:GetAttribute("HuntBay") or 0))
        if valid(practice) then guide = practice end
    end
    outline.Adornee, outline.Enabled = target, target ~= nil
    local labelled = target or guide
    badge.Adornee, badge.Enabled = labelled and labelled.Body or nil, labelled ~= nil
    if guide then name.Text = touch and "Tap me first!" or "Click me first!" end
    if target then
        local finder = target:GetAttribute("Finder")
        local rule = target:GetAttribute("CatchRule")
        if target == chase and towable then
            name.Text = reel and "REEL IT IN" or (rule == "trunk" and "HOOK ITS TRUNK" or (rule == "stop" and "HOOK IT AT A STOP" or "HOOK IT"))
        elseif target == chase then
            name.Text = rule == "trunk" and "TAG THE TRUNK" or (rule == "stop" and "CATCH IT AT A STOP" or "TOUCH TO CATCH")
        elseif finder then name.Text = finder .. "'s chase"
        elseif target:GetAttribute("OwnerId") == player.UserId then name.Text = "Your practice car"
        else name.Text = "Parked car" end
    end
    local active, text = false, nil
    if chase and valid(chase) then
        local ends = chase:GetAttribute("EndsAt") or (gameTime + 8)
        text = string.format("Run into the car!   %ds", math.clamp(math.ceil(ends - gameTime), 0, 20))
        local pose = chase:GetAttribute("ChasePose")
        local rule = chase:GetAttribute("CatchRule")
        local left = text:match("%d+s$")
        if reel then text = reelInfo.text
        elseif towable then
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            local body = chase.Body
            local gap = root and (body.Position - root.Position) * Vector3.new(1, 0, 1)
            -- A long car is hooked by its nearer end (TowReel.trim), the same as on the server.
            local near = gap and gap.Magnitude - TowReel.trim(body.Size.Z) <= config.Reel.range
            local press = touch and "Tap HOOK!" or "Press H to HOOK it!"
            if t < ruleUntil and ruleText then
                text = ruleText .. "   " .. left
            elseif rule == "trunk" then
                -- The limo only takes the hook from behind its rear third, as the server checks.
                local o = root and body.CFrame:PointToObjectSpace(root.Position)
                local length = body.Size.Z + 2.5 * (chase:GetAttribute("Stretch") or 0)
                local behind = o and o.Z * math.cos(chase:GetAttribute("HeadingOffset") or 0) < -length / 6
                if not behind then text = "Get BEHIND it! Only its trunk can be hooked."
                elseif near then text = "Behind it! " .. press
                else text = "Get closer, staying behind it!" end
                text = text .. "   " .. left
            elseif rule == "stop" then
                if pose == "stop" then text = (near and "It stopped! " .. press or "It stopped! Get closer!") .. "   " .. left
                else text = "Meet it at a BUS STOP, then HOOK it!   " .. left end
            elseif near then
                text = (touch and "In range! Tap HOOK!" or "In range! Press H to HOOK it!") .. "   " .. left
            else
                text = "Get closer, then HOOK it!   " .. left
            end
        elseif t < ruleUntil and ruleText then text = ruleText .. "   " .. left
        elseif rule == "trunk" then
            text = (pose == "backing" and "It's backing up! Tag its trunk!"
                or (pose == "stop" and "It's stuck! Tag its trunk!" or "Only the trunk counts. Get behind it!")) .. "   " .. left
        elseif rule == "stop" then
            text = (pose == "stop" and "It stopped! Touch it now!" or "Beat it to the yellow BUS STOP!") .. "   " .. left
        elseif pose == "cornered" then text = "It's cornered! Block its way out.   " .. left
        elseif pose == "tired" or pose == "trip" or pose == "yawn" then text = "It stopped! Run into it!   " .. left end
        active = true
    elseif t < hintUntil then
        text, active = hintText, true
    elseif player:GetAttribute("HuntSave")=="blocked" then
        text="Couldn’t open your save. Rejoin to try again."
    elseif player:GetAttribute("HuntSave")=="loading" then
        text="Opening your garage…"
    elseif (player:GetAttribute("HuntBay") or 0) == 0 then
        text = "Waiting for an open garage bay."
    elseif valid(selected) then
        text=touch and "Press HONK to wake this car." or "Press H or HONK to wake this car."
    elseif player:GetAttribute("HuntTrained") then
        local tier=player:GetAttribute("HuntTier") or 1
        local complete=(player:GetAttribute("HuntOwned"..(2*tier-1)) or 0)>0
            and (player:GetAttribute("HuntOwned"..(2*tier)) or 0)>0
        local nextHorn=book.Horns[tier+1]
        if complete and nextHorn then
            text="Open Horns for Row "..nextHorn.row.." · "..nextHorn.price.." coins."
        elseif tier>1 and not complete then
            text="Your "..book.Horns[tier].name.." wakes Row "..book.Horns[tier].row..". Watch for movement."
        else
            -- Rotate the three rules of the lot while the player is looking around. The practice
            -- Wagback is the only catch so far until a public Row A car is caught.
            local found = (player:GetAttribute("HuntOwned1") or 0) + (player:GetAttribute("HuntOwned2") or 0)
            local list = (tier == 1 and found <= 1) and firstTips or tips
            text = list[math.floor(t / 6) % #list + 1]
        end
    elseif nearPractice() then
        text = touch and "Tap this car, then HONK to wake it." or "Click this car, then H to wake it."
    elseif touch then
        text = "Tap the car that moves. Then press HONK."
    else
        text = "Click the car that moves. Then press H or HONK."
    end
    if text ~= lastText or active ~= lastActive then hud.hint(text, active); lastText, lastActive = text, active end
    hud.charge(1 - math.max(0, nextHonk - t))
end)
-- The server makes this player's profile on join and sets HuntSave then; a "ready" sent before
-- that would be dropped.
task.spawn(function()
    while player:GetAttribute("HuntSave") == nil do player.AttributeChanged:Wait() end
    remote:FireServer("ready")
end)
task.spawn(function()
    local samples = {}
    for _, id in ipairs({"rbxassetid://9120386436", "rbxasset://sounds/electronicpingshort.wav", "rbxasset://sounds/action_footsteps_plastic.mp3",
        "rbxasset://sounds/action_jump_land.mp3", "rbxasset://sounds/action_falling.mp3"}) do
        local s = Instance.new("Sound")
        s.SoundId = id
        table.insert(samples, s)
    end
    pcall(function() ContentProvider:PreloadAsync(samples) end)
    for _, s in ipairs(samples) do s:Destroy() end
end)
