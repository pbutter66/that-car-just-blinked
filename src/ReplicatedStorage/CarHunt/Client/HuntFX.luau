-- Juice in the game's voxel style, all local to this player:
--   * glowing cubes tagged FloatCube (garage stands, horn shop) bob and spin;
--   * sign bulbs tagged MarqueeBulb chase each other (attributes Step 0-2, Lit, Dim);
--   * cube bursts when a horn honks, a car is revealed and a car is caught;
--   * coins that fly into the coin counter, and "+coins" pop-ups beside it.
-- With FX set to low (effects.reduced) the floating cubes hold still, bursts are a third the size
-- and fewer coins fly. The pieces on screen live in StarterGui.FxGui and are found by name.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")

local FX = {}
local GOLD = Color3.fromRGB(255, 196, 52)
local CREAM = Color3.fromRGB(255, 248, 232)
local CONFETTI = {Color3.fromRGB(70, 240, 255), GOLD, Color3.fromRGB(255, 92, 210), Color3.fromRGB(150, 228, 108), CREAM}
-- Licensed library sounds (Roblox / APM / Pro Sound Effects) and built-in clicks.
local SOUND = {
    reveal = "rbxassetid://9126228631",
    catch = "rbxassetid://1839881844",
    upgrade = "rbxassetid://1839982934",
    coin = "rbxasset://sounds/electronicpingshort.wav",
}
local MAX_SHARDS = 260

function FX.new(effects, hud, gui, player)
    local self = {}
    local folder = Instance.new("Folder")
    folder.Name = "LocalHuntFx"
    folder.Parent = workspace
    local layer = gui:WaitForChild("CoinLayer")
    local templates = gui:WaitForChild("Templates")
    local rng = Random.new()

    -- Floating cubes --------------------------------------------------------------------------
    local floats = {}
    local function addFloat(p)
        if p:IsA("BasePart") then
            floats[p] = {home = p.CFrame, phase = rng:NextNumber(0, 6.28), spin = rng:NextNumber(0.5, 1.3), bob = rng:NextNumber(0.25, 0.45)}
        end
    end
    for _, p in ipairs(CollectionService:GetTagged("FloatCube")) do addFloat(p) end
    CollectionService:GetInstanceAddedSignal("FloatCube"):Connect(addFloat)
    CollectionService:GetInstanceRemovedSignal("FloatCube"):Connect(function(p) floats[p] = nil end)

    -- Marquee bulbs: one in three is lit, and the lit one steps along ---------------------------
    local bulbPhase, bulbAt = -1, 0
    local function stepBulbs(now)
        if now - bulbAt < 0.28 then return end
        bulbAt = now
        bulbPhase = (bulbPhase + 1) % 3
        for _, p in ipairs(CollectionService:GetTagged("MarqueeBulb")) do
            local color = p:GetAttribute(p:GetAttribute("Step") == bulbPhase and "Lit" or "Dim")
            if color then p.Color = color end
        end
    end

    -- Cube shards -----------------------------------------------------------------------------
    local shards, count = {}, 0
    local function shard(pos, vel, color, size, life, gravity, glow)
        if count >= MAX_SHARDS then return end
        local p = Instance.new("Part")
        p.Name = "Shard"
        p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
        p.Material = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
        p.Color = color
        p.Size = Vector3.one * size
        p.CFrame = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), 0)
        p.Parent = folder
        count += 1
        shards[p] = {vel = vel, born = os.clock(), life = life, size = size, gravity = gravity,
            spin = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * 9}
    end
    local function scaled(n) return effects.reduced and math.max(1, math.floor(n / 3)) or n end

    -- A horn blast: a flat ring of small gold cubes racing out along the ground.
    function self.honk(pos, mine)
        local cam = workspace.CurrentCamera
        if not cam or (cam.CFrame.Position - pos).Magnitude > 120 then return end
        local n = scaled(mine and 18 or 10)
        for i = 1, n do
            local a = (i / n) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
            local dir = Vector3.new(math.cos(a), 0, math.sin(a))
            shard(pos - Vector3.new(0, 2.2, 0) + dir * 1.2, dir * rng:NextNumber(20, 26) + Vector3.new(0, rng:NextNumber(2, 5), 0),
                i % 3 == 0 and CREAM or GOLD, 0.38, 0.5, 12, true)
        end
    end

    -- A car comes alive: a big burst of glowing cubes in its colour, a ring, and a "!" over it.
    function self.reveal(model, color)
        local body = model and model:FindFirstChild("Body")
        if not body then return end
        local pos = body.Position + Vector3.new(0, 1.5, 0)
        color = color or Color3.fromRGB(70, 240, 255)
        for i = 1, scaled(34) do
            local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.3, 1.4), rng:NextNumber(-1, 1)).Unit
            shard(pos, dir * rng:NextNumber(14, 26), i % 4 == 0 and CREAM or color, rng:NextNumber(0.35, 0.7), rng:NextNumber(0.7, 1.1), 30, true)
        end
        for i = 1, scaled(16) do
            local a = (i / 16) * math.pi * 2
            local dir = Vector3.new(math.cos(a), 0, math.sin(a))
            shard(body.Position - Vector3.new(0, 1, 0) + dir * 3, dir * 22, GOLD, 0.45, 0.45, 0, true)
        end
        local bang = templates:FindFirstChild("RevealBang")
        if bang then
            local b = bang:Clone()
            b.Adornee = body
            b.Parent = gui.Parent
            local mark = b:FindFirstChild("Mark")
            local pop = mark and mark:FindFirstChild("Pop")
            if pop then
                pop.Scale = 0.2
                TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
            end
            task.delay(1.1, function()
                if mark then TweenService:Create(mark, TweenInfo.new(0.25), {TextTransparency = 1}):Play() end
                task.wait(0.3)
                b:Destroy()
            end)
        end
        effects.sound(SoundService, SOUND.reveal, 1.1, 0.45, 2)
    end

    -- A catch: a fountain of gold "coin" cubes and confetti cubes in the palette.
    function self.catch(pos)
        for i = 1, scaled(30) do
            local dir = Vector3.new(rng:NextNumber(-0.5, 0.5), 1, rng:NextNumber(-0.5, 0.5)).Unit
            shard(pos, dir * rng:NextNumber(24, 38), GOLD, rng:NextNumber(0.5, 0.75), rng:NextNumber(1.2, 1.6), 46, true)
        end
        for i = 1, scaled(46) do
            local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.6, 1.6), rng:NextNumber(-1, 1)).Unit
            shard(pos, dir * rng:NextNumber(16, 30), CONFETTI[i % #CONFETTI + 1], rng:NextNumber(0.25, 0.45), rng:NextNumber(1.4, 2.2), 22, i % 2 == 0)
        end
        effects.sound(SoundService, SOUND.catch, 1, 0.35, 3)
    end

    -- A new horn: gold cubes spiral up around the player.
    function self.upgrade()
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not root then return end
        for i = 1, scaled(40) do
            local a = i * 0.7
            local dir = Vector3.new(math.cos(a), 0, math.sin(a))
            shard(root.Position - Vector3.new(0, 2.5, 0) + dir * 2.4, Vector3.new(0, rng:NextNumber(10, 22), 0) + dir * 2,
                i % 3 == 0 and Color3.fromRGB(70, 240, 255) or GOLD, rng:NextNumber(0.35, 0.6), rng:NextNumber(1, 1.6), 4, true)
        end
        effects.sound(SoundService, SOUND.upgrade, 1, 0.35, 4.5)
    end

    -- Screen coins --------------------------------------------------------------------------
    local lastTick = 0
    local function coinTarget()
        local icon = hud.coinIcon
        if not icon or not icon.Visible or icon.AbsoluteSize.X == 0 then return nil end
        -- FxGui ignores the top-bar inset; the HUD may not, so its positions start below the bar.
        local home = icon:FindFirstAncestorOfClass("ScreenGui")
        local inset = (home and not home.IgnoreGuiInset) and GuiService:GetGuiInset() or Vector2.zero
        return icon.AbsolutePosition + icon.AbsoluteSize / 2 + inset
    end
    -- n coins burst out of a screen point (default: the middle) and fly into the coin counter.
    function self.flyCoins(n, from)
        local target = coinTarget()
        local template = templates:FindFirstChild("FlyCoin")
        if not target or not template then return end
        local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1000, 600)
        from = from or view / 2
        n = effects.reduced and math.min(n, 4) or n
        for i = 1, n do
            local c = template:Clone()
            c.Visible = true -- the templates stay hidden in FxGui.Templates
            c.Position = UDim2.fromOffset(from.X, from.Y)
            c.Parent = layer
            local a = rng:NextNumber(0, math.pi * 2)
            local out = from + Vector2.new(math.cos(a), math.sin(a)) * rng:NextNumber(50, 130)
            local first = TweenService:Create(c, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.fromOffset(out.X, out.Y)})
            first:Play()
            first.Completed:Connect(function()
                task.wait(i * 0.035)
                local size = c.Size
                local fly = TweenService:Create(c, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                    {Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(size.X.Offset * 0.6, size.Y.Offset * 0.6)})
                fly:Play()
                fly.Completed:Connect(function()
                    c:Destroy()
                    hud.bump()
                    local now = os.clock()
                    if now - lastTick > 0.06 then
                        lastTick = now
                        effects.sound(SoundService, SOUND.coin, 1.9 + rng:NextNumber(0, 0.25), 0.12, 0.5)
                    end
                end)
            end)
        end
    end
    -- "+N" floating up beside the coin counter.
    function self.popup(text, big)
        local target = coinTarget()
        local template = templates:FindFirstChild("Popup")
        if not target or not template then return end
        local p = template:Clone()
        p.Visible = true
        p.Text = text
        p.TextSize = big and 34 or 22
        -- Starts just above the coin and rate chips so it never covers the numbers.
        local x = target.X + 70 + rng:NextNumber(-8, 8)
        local y = target.Y - 24
        p.Position = UDim2.fromOffset(x, y)
        p.Parent = layer
        local stroke = p:FindFirstChildOfClass("UIStroke")
        TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Position = UDim2.fromOffset(x, y - (big and 40 or 26)), TextTransparency = 1}):Play()
        if stroke then TweenService:Create(stroke, TweenInfo.new(0.9), {Transparency = 1}):Play() end
        task.delay(1, function() p:Destroy() end)
    end
    function self.screenPoint(pos)
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local p, on = cam:WorldToViewportPoint(pos)
        if not on then return nil end
        return Vector2.new(p.X, p.Y)
    end

    -- One step for everything that moves -------------------------------------------------------
    RunService.Heartbeat:Connect(function(dt)
        local now = os.clock()
        for p, s in pairs(shards) do
            local age = (now - s.born) / s.life
            if age >= 1 or not p.Parent then
                shards[p] = nil
                count -= 1
                p:Destroy()
            else
                s.vel = s.vel * (1 - math.min(1, dt * 1.6)) - Vector3.new(0, s.gravity * dt, 0)
                local cf = p.CFrame
                p.CFrame = (cf + s.vel * dt) * CFrame.Angles(s.spin.X * dt, s.spin.Y * dt, s.spin.Z * dt)
                if age > 0.6 then p.Size = Vector3.one * s.size * (1 - (age - 0.6) / 0.4) end
            end
        end
        if effects.reduced then return end
        stepBulbs(now)
        local cam = workspace.CurrentCamera
        local eye = cam and cam.CFrame.Position
        for p, f in pairs(floats) do
            if p.Parent and eye and (f.home.Position - eye).Magnitude < 160 then
                p.CFrame = f.home * CFrame.new(0, math.sin(now * 1.6 + f.phase) * f.bob, 0)
                    * CFrame.Angles(now * f.spin, now * f.spin * 1.3 + f.phase, 0)
            end
        end
    end)
    return self
end

return FX
