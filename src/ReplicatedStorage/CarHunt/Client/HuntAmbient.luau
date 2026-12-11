-- Harmless movements with a visible cause: a gust of leaves along a row, a runaway shopping
-- cart, a bird landing on a roof. The server picks the car and the moment; every client plays
-- the same little scene. A car that moved because of one of these is not alive.
local Ambient = {}

local function part(parent, name, size, color, shape)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.Color = color
    p.Material = Enum.Material.SmoothPlastic
    p.Shape = shape or Enum.PartType.Block
    p.Anchored = true
    p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
    p.CastShadow = false
    p.Parent = parent
    return p
end

-- A small wire shopping cart, built around its own floor point, front toward +Z. It matches the
-- parked carts in the corrals (ServerStorage.StudStyle.PropKit), a size up.
local function buildCart(parent)
    local m = Instance.new("Model")
    m.Name = "RunawayCart"
    local metal = Color3.fromRGB(196, 206, 224)
    local red, coral = Color3.fromRGB(228, 66, 70), Color3.fromRGB(255, 122, 92)
    local bits = {}
    local function add(name, size, offset, color, shape)
        local p = part(m, name, size, color or metal, shape)
        table.insert(bits, {part = p, offset = offset})
        return p
    end
    local function bar(name, thick, a, b, color)
        add(name, Vector3.new(thick, thick, (b - a).Magnitude + thick * 0.8), CFrame.lookAt((a + b) / 2, b), color)
    end
    local V = Vector3.new
    for _, x in ipairs({-0.95, 0.95}) do
        for _, z in ipairs({-1.3, 1.3}) do
            add("Wheel", V(0.3, 0.6, 0.6), CFrame.new(x, 0.3, z), Color3.fromRGB(50, 54, 68), Enum.PartType.Cylinder)
            bar("Upright", 0.18, V(x, 0.45, z), V(x * 1.04, 1.3, z))
        end
        bar("Rail", 0.2, V(x, 0.62, -1.3), V(x, 0.62, 1.3))
    end
    bar("Rail", 0.2, V(-0.95, 0.62, 1.3), V(0.95, 0.62, 1.3))
    add("Floor", V(2.2, 0.16, 3.2), CFrame.new(0, 1.3, 0))
    for _, y in ipairs({2.02, 2.74}) do
        local t = y > 2.4 and 0.22 or 0.12
        for _, x in ipairs({-1.18, 1.18}) do bar("Basket", t, V(x, y, -1.65), V(x, y, 1.65)) end
        for _, z in ipairs({-1.65, 1.65}) do bar("Basket", t, V(-1.18, y, z), V(1.18, y, z)) end
    end
    for _, x in ipairs({-1.18, 1.18}) do
        for _, z in ipairs({-1.65, -0.83, 0, 0.83, 1.65}) do bar("Wire", 0.11, V(x * 0.93, 1.3, z * 0.96), V(x, 2.74, z)) end
    end
    for _, z in ipairs({-1.65, 1.65}) do
        for _, x in ipairs({-0.45, 0.45}) do bar("Wire", 0.11, V(x, 1.3, z * 0.95), V(x, 2.74, z)) end
    end
    add("Flap", V(1.9, 0.75, 0.12), CFrame.new(0, 2.3, -1.58), coral)
    for _, x in ipairs({-1.08, 1.08}) do bar("Post", 0.18, V(x, 2.7, -1.6), V(x, 3.15, -2.15)) end
    bar("Handle", 0.32, V(-1.2, 3.15, -2.15), V(1.2, 3.15, -2.15), red)
    m.Parent = parent
    return m, bits
end

-- A round little bird, about two studs long, facing +Z. Drawn a bit larger than life so it reads
-- on a car roof from across the row.
local BIRD = 1.5
local function buildBird(parent)
    local m = Instance.new("Model")
    m.Name = "LotBird"
    local bits, wings = {}, {}
    local function add(name, size, offset, color, shape)
        local p = part(m, name, size * BIRD, color, shape)
        table.insert(bits, {part = p, offset = CFrame.new(offset.Position * BIRD) * offset.Rotation})
        return p
    end
    local slate, belly = Color3.fromRGB(72, 94, 124), Color3.fromRGB(236, 226, 206)
    add("Body", Vector3.new(0.9, 0.85, 1.15), CFrame.new(0, 0.55, 0), slate, Enum.PartType.Ball)
    add("Belly", Vector3.new(0.7, 0.6, 0.8), CFrame.new(0, 0.42, 0.12), belly, Enum.PartType.Ball)
    add("Head", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, 1.02, 0.45), slate, Enum.PartType.Ball)
    add("Beak", Vector3.new(0.16, 0.14, 0.3), CFrame.new(0, 0.98, 0.84), Color3.fromRGB(242, 156, 48))
    add("EyeL", Vector3.new(0.12, 0.12, 0.12), CFrame.new(-0.22, 1.1, 0.66), Color3.fromRGB(20, 20, 24), Enum.PartType.Ball)
    add("EyeR", Vector3.new(0.12, 0.12, 0.12), CFrame.new(0.22, 1.1, 0.66), Color3.fromRGB(20, 20, 24), Enum.PartType.Ball)
    add("Tail", Vector3.new(0.42, 0.08, 0.55), CFrame.new(0, 0.66, -0.68) * CFrame.Angles(0.35, 0, 0), slate)
    add("LegL", Vector3.new(0.07, 0.3, 0.07), CFrame.new(-0.16, 0.12, 0.05), Color3.fromRGB(242, 156, 48))
    add("LegR", Vector3.new(0.07, 0.3, 0.07), CFrame.new(0.16, 0.12, 0.05), Color3.fromRGB(242, 156, 48))
    for _, side in ipairs({-1, 1}) do
        local w = part(m, "Wing", Vector3.new(0.85, 0.08, 0.6) * BIRD, Color3.fromRGB(58, 76, 104))
        table.insert(wings, {part = w, side = side})
    end
    m.Parent = parent
    return m, bits, wings
end

local function place(bits, cf)
    for _, b in ipairs(bits) do b.part.CFrame = cf * b.offset end
end

local function fade(model, alpha)
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            local base = p:GetAttribute("BaseAlpha")
            if base == nil then base = p.Transparency; p:SetAttribute("BaseAlpha", base) end
            p.Transparency = base + (1 - base) * alpha
        end
    end
end

local function smooth(f) return f * f * (3 - 2 * f) end

function Ambient.new(lot, effects)
    local self = {}
    local cars = lot.ParkedCars
    local folder = Instance.new("Folder")
    folder.Name = "LocalAmbient"
    folder.Parent = workspace
    local scenes = {}
    local groundY = lot.Asphalt.Position.Y + lot.Asphalt.Size.Y / 2
    local config = require(script.Parent.Parent.Shared.BlinkConfig)
    -- Whether a scene also sets off the car's own clue or a lamp flicker (look-alikes): hashed
    -- from the scene's start and the stall, so every client agrees. `salt` keeps the clue and
    -- the lamp draws independent of each other.
    local function twitches(model, start, share, salt)
        local body = model:FindFirstChild("Body")
        if not body or not share then return false end
        local seed = math.abs(body.Position.X * 0.09 + body.Position.Z * 0.14) + 7.1 + (salt or 0)
        return config.hash(math.floor(start * 100) % 1000000, seed) < share
    end

    local function rowCars(letter)
        local list = {}
        for _, m in ipairs(cars:GetChildren()) do
            if m.Name:sub(1, 1) == letter and m:FindFirstChild("Body") then table.insert(list, m) end
        end
        return list
    end
    local function parked(m)
        return m.Parent == cars and m:GetAttribute("HuntState") == "parked"
    end

    local function gust(letter, dir, start)
        local list = rowCars(letter)
        if #list == 0 then return end
        local z = 0
        for _, m in ipairs(list) do z = z + m.Body.Position.Z end
        z = z / #list
        local half = lot.Asphalt.Size.X / 2
        local x0 = lot.Asphalt.Position.X - dir * (half + 4)
        local colours = {Color3.fromRGB(214, 128, 46), Color3.fromRGB(236, 182, 62), Color3.fromRGB(156, 168, 72), Color3.fromRGB(196, 94, 52)}
        local leaves = {}
        local count = effects.reduced and 6 or 14
        for i = 1, count do
            local leaf = part(folder, "Leaf", Vector3.new(0.75, 0.06, 0.5), colours[(i - 1) % #colours + 1])
            table.insert(leaves, {part = leaf, z = z + (math.random() * 2 - 1) * 11, y = groundY + 0.5 + math.random() * 3.2,
                delay = math.random() * 0.9, speed = 34 + math.random() * 10, spin = math.random() * 6, phase = math.random() * 6})
        end
        local touched = {}
        local scene = {ends = start + (2 * half + 8) / 34 + 1.2}
        function scene.step(t)
            for _, l in ipairs(leaves) do
                local age = t - start - l.delay
                local x = x0 + dir * l.speed * math.max(age, 0)
                l.part.Transparency = age < 0 and 1 or 0
                l.part.CFrame = CFrame.new(x, l.y + 1.1 * math.abs(math.sin(age * 3 + l.phase)), l.z + math.sin(age * 2 + l.phase) * 1.5)
                    * CFrame.Angles(age * l.spin, age * 4, age * 2.5)
            end
            -- Each car rocks as the front of the gust reaches it.
            local front = x0 + dir * 38 * (t - start)
            for _, m in ipairs(list) do
                if not touched[m] and m.Parent == cars and (front - m.Body.Position.X) * dir > 0 then
                    touched[m] = true
                    if parked(m) then
                        effects.nudge(m, "wobble")
                        local reach = start + (m.Body.Position.X - x0) * dir / 38
                        if twitches(m, start, config.Ambient.gustTwitch) then
                            effects.twitch(m, reach + 0.1)
                        end
                        if twitches(m, start, config.Ambient.gustFlicker, 31.7) then
                            effects.flicker(m, reach + 0.05)
                        end
                    end
                end
            end
        end
        function scene.stop() for _, l in ipairs(leaves) do l.part:Destroy() end end
        effects.sound(workspace.CurrentCamera, "rbxasset://sounds/action_falling.mp3", 0.55, 0.12, 2.4)
        return scene
    end

    local function cart(car, side, start)
        local body = car:FindFirstChild("Body")
        if not body then return end
        local model, bits = buildCart(folder)
        local x = body.Position.X + (math.random() * 2 - 1) * 1.6
        -- Stop with the cart's nose just touching whatever sticks out furthest (bumper, step).
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Include
        params.FilterDescendantsInstances = {car}
        local face = body.Position.Z + side * body.Size.Z / 2
        for _, h in ipairs({1.2, 1.9, 2.6}) do
            local hit = workspace:Raycast(Vector3.new(x, groundY + h, face + side * 14), Vector3.new(0, 0, -side * 20), params)
            if hit and (hit.Position.Z - face) * side > 0 then face = hit.Position.Z end
        end
        local stopZ = face + side * 2.0
        local fromZ = stopZ + side * 18
        local facing = CFrame.Angles(0, side > 0 and math.pi or 0, 0) * CFrame.Angles(0, (math.random() * 2 - 1) * 0.25, 0)
        local roll, rest = 1.7, 5
        local hit = false
        local scene = {ends = start + roll + 0.35 + rest + 0.7}
        function scene.step(t)
            local age = t - start
            local z
            if age < roll then
                z = fromZ + (stopZ - fromZ) * (math.max(age, 0) / roll) ^ 1.25
            else
                if not hit then
                    hit = true
                    if car.Parent == cars and parked(car) then
                        effects.nudge(car, "bump", -side)
                        if twitches(car, start, config.Ambient.twitch) then effects.twitch(car, start + roll + 0.05) end
                        if twitches(car, start, config.Ambient.flicker, 31.7) then effects.flicker(car, start + roll + 0.02) end
                    end
                    effects.sound(body, "rbxasset://sounds/action_jump_land.mp3", 0.7, 0.35, 0.6)
                end
                local back = math.min((age - roll) / 0.35, 1)
                z = stopZ + side * 0.6 * math.sin(back * math.pi / 2)
            end
            place(bits, CFrame.new(x, groundY, z) * facing)
            local out = age - roll - 0.35 - rest
            fade(model, math.clamp(out / 0.7, 0, 1))
        end
        function scene.stop() model:Destroy() end
        return scene
    end

    local function bird(car, _, start)
        local body = car:FindFirstChild("Body")
        if not body then return end
        local spot = body.Position + Vector3.new((math.random() * 2 - 1) * 1.2, 0, (math.random() * 2 - 1) * 2.5)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Include
        params.FilterDescendantsInstances = {car}
        local hit = workspace:Raycast(spot + Vector3.new(0, 30, 0), Vector3.new(0, -40, 0), params)
        local land = hit and hit.Position or (spot + Vector3.new(0, body.Size.Y / 2 + 2, 0))
        local angle = math.random() * math.pi * 2
        local away = Vector3.new(math.cos(angle), 0, math.sin(angle))
        local from = land + away * 26 + Vector3.new(0, 15, 0)
        local to = land - away * 30 + Vector3.new(0, 18, 0)
        local model, bits, wings = buildBird(folder)
        local fly, stay, leave = 1.5, 3.6, 1.4
        local landed = false
        local scene = {ends = start + fly + stay + leave}
        function scene.step(t)
            local age = t - start
            local pos, look, flap
            if age < fly then
                local f = smooth(math.max(age, 0) / fly)
                pos = from:Lerp(land, f) + Vector3.new(0, math.sin(f * math.pi) * 3, 0)
                look = (land - from) * Vector3.new(1, 0, 1)
                flap = math.sin(age * 30) * 0.9
            elseif age < fly + stay then
                if not landed then
                    landed = true
                    if car.Parent == cars and parked(car) then
                        effects.nudge(car, "dip")
                        if twitches(car, start, config.Ambient.twitch) then effects.twitch(car, start + fly + 0.35) end
                        if twitches(car, start, config.Ambient.flicker, 31.7) then effects.flicker(car, start + fly + 0.05) end
                    end
                end
                local hop = math.max(0, math.sin((age - fly) * 5)) ^ 8 * 0.25
                pos = land + Vector3.new(0, hop, 0)
                look = (-away + Vector3.new(math.sin(age * 1.7) * 0.6, 0, 0)) * Vector3.new(1, 0, 1)
                flap = 0.08
            else
                local f = (age - fly - stay) / leave
                pos = land:Lerp(to, f * f)
                look = (to - land) * Vector3.new(1, 0, 1)
                flap = math.sin(age * 30) * 0.9
            end
            if look.Magnitude < 0.01 then look = Vector3.new(0, 0, 1) end
            local cf = CFrame.lookAt(pos, pos + look.Unit)
            -- lookAt faces -Z; the bird was built facing +Z.
            cf = cf * CFrame.Angles(0, math.pi, 0)
            place(bits, cf)
            for _, w in ipairs(wings) do
                w.part.CFrame = cf * CFrame.new(w.side * 0.4 * BIRD, 0.68 * BIRD, -0.05) * CFrame.Angles(0, 0, w.side * flap)
                    * CFrame.new(w.side * 0.38 * BIRD, 0, 0)
            end
            fade(model, age > fly + stay + leave - 0.3 and 1 or 0)
        end
        function scene.stop() model:Destroy() end
        return scene
    end

    local kinds = {gust = gust, cart = cart, bird = bird}
    function self.play(kind, target, side, start)
        local make = kinds[kind]
        if not make or target == nil then return end
        if kind ~= "gust" and (typeof(target) ~= "Instance" or target.Parent ~= cars) then return end
        local scene = make(target, side or 1, start or workspace:GetServerTimeNow())
        if scene then table.insert(scenes, scene) end
    end
    function self.step(t)
        for i = #scenes, 1, -1 do
            local s = scenes[i]
            if t >= s.ends then
                s.stop()
                table.remove(scenes, i)
            else
                s.step(t)
            end
        end
    end
    return self
end

return Ambient