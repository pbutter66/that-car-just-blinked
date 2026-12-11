-- HUD behaviour. The HUD itself is built in Studio: StarterGui.HuntGui. This module only finds its
-- pieces by name and fills in text, colours and visibility, so you can move, resize and restyle
-- anything in the editor. Keep the names (and parent/child structure) of the pieces listed in
-- Hud.new; everything else (colours, fonts, sizes, strokes, extra decoration) is yours to change.
--
-- Scaling: every UIScale named "AutoScale" is set from the screen size. HuntGui's attributes
-- DesignSize (the screen size the HUD is drawn for) and MinScale (how small it may get) control it.
-- Delete an AutoScale to keep that piece at its editor size.
--
-- Pictures: static icons are ImageLabels set in the editor. Pictures that change with the game
-- (sound on/off, HONK/HOOK/REEL, species cards) come from the attributes on HuntGui.Art; paste a new
-- rbxassetid there to swap one. An empty or missing attribute falls back to the old look.
local TweenService = game:GetService("TweenService")
local Hud = {}

-- Colours the scripts switch to for states (the resting colours come from the editor).
local GOLD = Color3.fromRGB(255, 198, 64)
local CORAL = Color3.fromRGB(255, 112, 86)

-- 950 -> "950", 12400 -> "12.4K", 3000000 -> "3M" (simulator-style short numbers).
local function short(n)
    n = math.floor(n + 0.5)
    if n < 1000 then return tostring(n) end
    local units = {{1e12, "T"}, {1e9, "B"}, {1e6, "M"}, {1e3, "K"}}
    for _, u in ipairs(units) do
        if n >= u[1] then
            local v = n / u[1]
            local text = v >= 100 and string.format("%d", math.floor(v)) or string.format("%.1f", math.floor(v * 10) / 10)
            return (text:gsub("%.0$", "")) .. u[2]
        end
    end
    return tostring(n)
end
Hud.short = short

local function need(parent, path)
    local node = parent
    for name in path:gmatch("[^%.]+") do
        local child = node:WaitForChild(name, 10)
        if not child then
            error("HuntGui is missing " .. node:GetFullName() .. "." .. name .. " (it is looked up by name; rename it back)")
        end
        node = child
    end
    return node
end

function Hud.new(screen)
    local self = {short = short}
    local left = need(screen, "LeftColumn")
    local status = need(left, "HuntStatus")
    local coins = need(status, "Wallet.CoinChip.Coins")
    -- Coins fly into this icon (HuntFX); the chip's UIScale named Bump pops when they land.
    self.coinIcon = status.Wallet.CoinChip:FindFirstChild("CoinIcon")
    local bumpScale = status.Wallet.CoinChip:FindFirstChild("Bump")
    local shown, target, counting = nil, 0, false
    local rate = need(status, "Wallet.RateChip.Rate")
    local bayLabel = need(status, "Wallet.BayChip.Bay")
    local hint = need(status, "Instruction")
    local menuBar = need(left, "MenuBar")
    self.book = need(menuBar, "Book")
    self.garage = need(menuBar, "Garage")
    self.shop = need(menuBar, "Shop")
    local streakPill = need(menuBar, "IdStreak")
    local settings = need(screen, "Settings")
    self.sound = need(settings, "Mute")
    self.effects = need(settings, "Effects")
    local actions = need(screen, "Actions")
    self.honk = need(actions, "Honk")
    self.ping = need(actions, "Ping")
    local keyHint = self.honk:FindFirstChild("KeyHint")
    local fill = need(self.honk, "Recharge.Fill")
    local card = need(screen, "CatchCard")
    local view = need(card, "GarageStand")
    local note, title, pay = need(card, "Bay"), need(card, "Species"), need(card, "Reward")
    local newBadge = card:FindFirstChild("NewBadge")
    self.seeGarage = need(card, "SeeGarage")
    local gauge = need(screen, "ReelGauge")
    local reelText = need(gauge, "State")
    local zone, snapZone = need(gauge, "Tension.Green"), need(gauge, "Tension.Snap")
    local needle, reeled = need(gauge, "Tension.Needle"), need(gauge, "ReeledIn.Fill")
    local unlockNote = need(screen, "SignReward")
    local welcome = screen:FindFirstChild("Welcome")
    local art = screen:FindFirstChild("Art")
    self.streakPill = streakPill

    function self.art(key)
        local id = art and art:GetAttribute(key)
        return type(id) == "string" and id ~= "" and id or nil
    end
    -- Picture on a button's Icon child (dimmed when dim is true). Only writes on a change, because
    -- the HONK button calls this every frame.
    function self.icon(button, key, dim)
        local icon, id = button:FindFirstChild("Icon"), self.art(key)
        if not icon or not id then return end
        if icon.Image ~= id then icon.Image = id end
        local fade = dim and 0.45 or 0
        if icon.ImageTransparency ~= fade then icon.ImageTransparency = fade end
    end

    local hintColor, needleColor, stateColor = hint.TextColor3, needle.BackgroundColor3, reelText.TextColor3
    local actionsHome, gaugeHome, cardHome = actions.Position, gauge.Position, card.Position
    card.Visible, gauge.Visible, unlockNote.Visible, streakPill.Visible = false, false, false, false
    self.ping.Visible = false

    local cam = Instance.new("Camera")
    cam.Parent = view
    view.CurrentCamera = cam
    local world = Instance.new("WorldModel")
    world.Parent = view
    local catchId = 0

    -- The catch card hides the status panel while it shows, if they would overlap (narrow screens).
    local function refreshLeft()
        if not card.Visible then left.Visible = true return end
        local a, b = left.AbsolutePosition, left.AbsoluteSize
        local c = card.AbsolutePosition
        left.Visible = not (c.X < a.X + b.X + 6 and c.Y < a.Y + b.Y)
    end

    -- info: {tension, progress, green = {low, high}, phase (0 calm, 1 revving, 2 surging), noSnap, text}
    function self.reel(info)
        gauge.Visible = info ~= nil
        if not info then return end
        zone.Position = UDim2.fromScale(info.green[1] / 100, 0)
        zone.Size = UDim2.fromScale((info.green[2] - info.green[1]) / 100, 1)
        snapZone.Visible = not info.noSnap
        needle.Position = UDim2.fromScale(math.clamp(info.tension / 100, 0, 1), 0.5)
        needle.BackgroundColor3 = info.phase == 2 and CORAL or (info.phase == 1 and GOLD or needleColor)
        reeled.Size = UDim2.fromScale(math.clamp(info.progress / 100, 0, 1), 1)
        reelText.Text = info.text
        reelText.TextColor3 = info.phase > 0 and GOLD or stateColor
    end

    function self.layout(size)
        local design = screen:GetAttribute("DesignSize")
        if typeof(design) ~= "Vector2" then design = Vector2.new(1000, 600) end
        local minScale = tonumber(screen:GetAttribute("MinScale")) or 0.7
        local scale = math.clamp(math.min(size.X / design.X, size.Y / design.Y), minScale, 1)
        for _, s in ipairs(screen:GetDescendants()) do
            if s:IsA("UIScale") and s.Name == "AutoScale" then s.Scale = scale end
        end
        -- Phones held sideways: the reel gauge drops to the bottom edge, between the thumbstick and
        -- the jump button, clear of the character and the cable. Elsewhere it stays where you put it.
        gauge.Position = size.Y < 500 and UDim2.new(gaugeHome.X.Scale, gaugeHome.X.Offset, 1, -8) or gaugeHome
        task.defer(refreshLeft)
        return size.X < 990
    end

    -- Touch screens: keep HONK (and Look here!) above Roblox's jump button.
    function self.liftAbove(jump)
        local bottom = screen.AbsolutePosition.Y + screen.AbsoluteSize.Y
        local gap = math.max(-actionsHome.Y.Offset, bottom - jump.AbsolutePosition.Y + 10)
        actions.Position = UDim2.new(actionsHome.X.Scale, actionsHome.X.Offset, actionsHome.Y.Scale, -gap)
    end
    function self.setTouch(on)
        if keyHint then keyHint.Visible = not on end
        -- Back to the editor position when a tablet player switches to a mouse or keyboard.
        if not on then actions.Position = actionsHome end
    end

    function self.unlock()
        unlockNote.Visible = true
        task.delay(3.2, function() unlockNote.Visible = false end)
    end
    function self.streak(count, multiplier)
        streakPill.Visible = count > 0
        streakPill.Text = string.format("ID STREAK ×%.1f", multiplier)
    end
    function self.bump()
        if not bumpScale then return end
        bumpScale.Scale = 1.14
        TweenService:Create(bumpScale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1}):Play()
    end
    -- The coin counter counts up (or down) to the new amount instead of jumping.
    local function countTo(amount)
        target = amount
        if not shown then shown = amount; coins.Text = short(amount) return end
        if counting then return end
        counting = true
        task.spawn(function()
            local from, start = shown, os.clock()
            local goal = target
            while true do
                if target ~= goal then from, start, goal = shown, os.clock(), target end
                local a = math.min((os.clock() - start) / 0.55, 1)
                shown = from + (goal - from) * (1 - (1 - a) ^ 3)
                coins.Text = short(shown)
                if a >= 1 and target == goal then break end
                task.wait()
            end
            shown = target
            coins.Text = short(target)
            counting = false
        end)
    end
    function self.wallet(amount, perSecond, bay, nextHorn)
        -- Once every horn is owned the button leads to the upgrades.
        self.shop.Text = nextHorn and ("HORNS · " .. short(nextHorn.price)) or "SHOP"
        countTo(amount)
        rate.Text = "+" .. short(perSecond) .. "/s"
        bayLabel.Text = bay > 0 and string.format("BAY %02d", bay) or "NO BAY YET"
    end
    function self.collection(found, total)
        -- The book icon says BOOK; the word itself no longer fits beside three icons.
        self.book.Text = string.format("%d/%d", found, total)
    end
    function self.hint(text, active)
        hint.Text = text
        hint.TextColor3 = active and GOLD or hintColor
    end
    function self.charge(fraction)
        fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
    end
    function self.dismissCatch()
        catchId = catchId + 1
        card.Visible = false
        refreshLeft()
        world:ClearAllChildren()
    end
    function self.caught(species, count, pad, perSecond, bay, preview, reward, towed)
        catchId = catchId + 1
        local current = catchId
        note.Text = string.format("YOUR GARAGE  ·  BAY %02d", bay)
        title.Text = species .. (towed and " towed in!" or " caught!")
        pay.Text = "+" .. short(reward or 15) .. " coins  ·  Garage +" .. short(perSecond) .. "/s"
        if not pad then note.Text = "KEPT IN YOUR BOOK" end
        if count > 1 then
            -- Repeat catches raise the species' stand (FieldGuide Book.Copies).
            local copies = require(script.Parent.Parent.Shared.FieldGuide).Copies
            local extra = math.clamp(count - 1, 0, copies.max)
            note.Text = "IN YOUR BOOK  ·  ×" .. count
            if pad and copies.step > 0 and count - 1 <= copies.max then
                note.Text = note.Text .. string.format("  ·  STAND +%d%%", math.floor(extra * copies.step * 100 + 0.5))
            end
        end
        if newBadge then newBadge.Visible = count == 1 end
        -- The species card (HuntGui.Art Card_<name without spaces>) replaces the turning 3D model.
        local cardArt = view:FindFirstChild("CardArt")
        local cardId = self.art("Card_" .. (species:gsub("%W", "")))
        if cardArt then
            cardArt.Image = cardId or ""
            cardArt.Visible = cardId ~= nil
        end
        card.Position = cardHome + UDim2.fromOffset(0, -16)
        card.Visible = true
        TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = cardHome}):Play()
        task.defer(refreshLeft)
        world:ClearAllChildren()
        task.spawn(function()
            if (cardId and cardArt) or not preview or current ~= catchId or not card.Visible then return end
            local display = require(script.Parent.HiddenMeshes).strip(preview:Clone())
            display:PivotTo(CFrame.new())
            display.Parent = world
            local r = display.Body.Size.Z
            cam.FieldOfView = 39
            cam.CFrame = CFrame.lookAt(Vector3.new(-1.0, 0.66, 1.1) * r, Vector3.new(0, 1, 0))
        end)
        task.delay(3.0, function()
            if current == catchId then
                card.Visible = false
                refreshLeft()
                world:ClearAllChildren()
            end
        end)
    end

    -- Welcome card: blinks, then fades after its ShowSeconds attribute (or on a click/tap). It is
    -- hidden in the editor; set its Enabled attribute to false to turn it off.
    if welcome and welcome:GetAttribute("Enabled") ~= false then
        local gone = false
        local function fade()
            if gone then return end
            gone = true
            if welcome:IsA("CanvasGroup") then
                local t = TweenService:Create(welcome, TweenInfo.new(0.5), {GroupTransparency = 1})
                t.Completed:Connect(function() welcome.Visible = false end)
                t:Play()
            else
                welcome.Visible = false
            end
        end
        welcome.Visible = true
        if welcome:IsA("CanvasGroup") then welcome.GroupTransparency = 0 end
        welcome.Active = true
        welcome.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then fade() end
        end)
        local eyes = welcome:FindFirstChild("Eyes")
        if eyes then
            task.spawn(function()
                for _ = 1, 2 do
                    task.wait(1.1)
                    for _, eye in ipairs(eyes:GetChildren()) do
                        if eye:IsA("GuiObject") then
                            local size = eye.Size
                            local shut = TweenService:Create(eye, TweenInfo.new(0.08), {Size = UDim2.new(size.X.Scale, size.X.Offset, 0, 4), Position = eye.Position + UDim2.fromOffset(0, size.Y.Offset / 2 - 2)})
                            local home = eye.Position
                            shut:Play()
                            task.delay(0.12, function()
                                TweenService:Create(eye, TweenInfo.new(0.1), {Size = size, Position = home}):Play()
                            end)
                        end
                    end
                end
            end)
        end
        task.delay(tonumber(welcome:GetAttribute("ShowSeconds")) or 5, fade)
    end
    return self
end

return Hud
