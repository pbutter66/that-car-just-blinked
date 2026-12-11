-- Parked cars and garage doorway beams turn see-through while they are between the camera and your
-- character. Roblox's camera zoom can't handle either one: the car bodies are non-colliding meshes
-- (so the camera passes straight into them), and a doorway beam sits above the line to your head.
local SeeThrough = {}

local AMOUNT = 0.75 -- how see-through a car in the way becomes
local DOOR = 0.92 -- doorway beams are several layers deep, so each must be nearly clear
-- A car the camera is inside (or grazing) disappears: half-seen layers would smear over the screen.
local SPEED = 6 -- fade per second
local ROOM = 0.6 -- studs of clear space kept around a car, so the camera never grazes it
local SHORT = 2 -- the sight line stops this far before the character: a car you lean on stays solid

-- Does the line from a to b pass through the box at cf with half-size half?
local function crosses(cf, half, a, b)
    a, b = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
    local d = b - a
    local enter, leave = 0, 1
    for _, axis in ipairs({"X", "Y", "Z"}) do
        if math.abs(d[axis]) < 1e-5 then
            if math.abs(a[axis]) > half[axis] then return false end
        else
            local near = (-half[axis] - a[axis]) / d[axis]
            local far = (half[axis] - a[axis]) / d[axis]
            if near > far then near, far = far, near end
            enter, leave = math.max(enter, near), math.min(leave, far)
            if enter > leave then return false end
        end
    end
    return true
end

-- The beam over a garage door and everything fixed to it (sign, trims, roller housing). The box it
-- is tested with reaches down to the floor, so looking through the doorway counts.
local function doorway(garage)
    local header = garage:FindFirstChild("EntryHeader")
    if not header then return nil end
    local size = header.Size
    local parts = {}
    for _, part in ipairs(garage:GetDescendants()) do
        if part:IsA("BasePart") then
            local at = header.CFrame:PointToObjectSpace(part.Position)
            if math.abs(at.X) <= size.X / 2 + 1 and at.Y >= -size.Y / 2 - 0.8 and at.Y <= size.Y / 2 + 0.5
                and math.abs(at.Z) <= 1.5 then
                table.insert(parts, part)
                for _, child in ipairs(part:GetChildren()) do
                    if child:IsA("SurfaceGui") then table.insert(parts, child) end
                end
            end
        end
    end
    local top, bottom = size.Y / 2 + 0.3, -header.Position.Y
    return {amount = 0, parts = parts, cf = header.CFrame * CFrame.new(0, (top + bottom) / 2, 0),
        half = Vector3.new(size.X / 2, (top - bottom) / 2, 0.8)}
end

function SeeThrough.new(lot)
    local cars = lot:WaitForChild("ParkedCars")
    local self = {}
    local found, doors = {}, {}
    local off = {} -- surface guis switched off here, to switch back on
    local last = os.clock()

    local function apply(list, amount)
        for _, item in ipairs(list) do
            if item:IsA("BasePart") then
                item.LocalTransparencyModifier = amount
            elseif item:IsA("SurfaceGui") then
                if amount > 0.4 and item.Enabled then
                    item.Enabled, off[item] = false, true
                elseif amount <= 0.4 and off[item] then
                    item.Enabled, off[item] = true, nil
                end
            end
        end
    end
    local function ease(entry, target, dt, list)
        if entry.amount == target then return end
        local step = SPEED * dt
        entry.amount = entry.amount + math.clamp(target - entry.amount, -step, step)
        apply(list or entry.model:GetDescendants(), entry.amount)
    end

    function self.step(camera)
        local now = os.clock()
        local dt = math.min(now - last, 0.1)
        last = now
        local eye = camera.CFrame.Position
        local to = camera.Focus.Position - eye
        local finish = to.Magnitude > SHORT and eye + to.Unit * (to.Magnitude - SHORT) or eye
        for model, entry in pairs(found) do
            if model.Parent ~= cars then
                apply(model:GetDescendants(), 0)
                found[model] = nil
            end
        end
        for _, model in ipairs(cars:GetChildren()) do
            local body = model:FindFirstChild("Body")
            if body then
                local entry = found[model]
                if not entry then
                    entry = {model = model, amount = 0, measure = 0}
                    found[model] = entry
                end
                -- Measured again each second: new cars arrive part by part, and poses change size.
                if now >= entry.measure then
                    entry.measure = now + 1
                    local cf, size = model:GetBoundingBox()
                    entry.offset, entry.half = body.CFrame:ToObjectSpace(cf), size / 2 + Vector3.one * ROOM
                end
                local box = body.CFrame * entry.offset
                local at, half = box:PointToObjectSpace(eye), entry.half
                local inside = math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z
                ease(entry, inside and 1 or (crosses(box, half, eye, finish) and AMOUNT or 0), dt)
            end
        end
        local garages = lot:FindFirstChild("Garages")
        for _, garage in ipairs(garages and garages:GetChildren() or {}) do
            local entry = doors[garage]
            if not entry then
                entry = doorway(garage)
                doors[garage] = entry
            end
            if entry then ease(entry, crosses(entry.cf, entry.half, eye, finish) and DOOR or 0, dt, entry.parts) end
        end
    end
    return self
end

return SeeThrough
