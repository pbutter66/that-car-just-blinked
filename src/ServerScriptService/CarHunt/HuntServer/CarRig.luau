local Book = require(game:GetService("ReplicatedStorage").CarHunt.Shared.FieldGuide)
local Rig = {}
local cream = Color3.fromRGB(255, 237, 177)
local ink = Color3.fromRGB(32, 43, 50)
local orange = Color3.fromRGB(234, 113, 63)

local function part(parent, name, size, cf, color, shape)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.CFrame = cf
    p.Color = color
    p.Material = Enum.Material.SmoothPlastic
    p.Shape = shape or Enum.PartType.Block
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.CastShadow = false
    p.Parent = parent
    return p
end

function Rig.prepare(model, species)
    local root = model.Body
    model.PrimaryPart = root
    local bits = model.CreatureFeatures
    local cf = root.CFrame
    for _, p in ipairs(bits:GetChildren()) do
        local suffix = p.Name:sub(-1)
        if suffix == "L" or suffix == "R" then p:SetAttribute("Stride", suffix == "L" and -1 or 1) end
        p:SetAttribute("RestPose", cf:ToObjectSpace(p.CFrame))
    end
    for _, p in ipairs(model:GetChildren()) do
        if p:IsA("BasePart") and p ~= root then
            p:SetAttribute("BodyRest", cf:ToObjectSpace(p.CFrame))
        end
    end
    if model:FindFirstChild("RearWiper") then
        model.RearWiper:SetAttribute("HingeRest", model.WiperMount.CFrame:ToObjectSpace(model.RearWiper.CFrame))
    end

end

function Rig.show(model, value)
    for _, p in ipairs(model.CreatureFeatures:GetChildren()) do
        p.Transparency = value and 0 or 1
    end
end

function Rig.preview(model,species)
    Rig.show(model,true)
    local body=model.Body
    local hinge=model:FindFirstChild("ShutterHinge") or model:FindFirstChild("SignHinge")
    local h=hinge and hinge:GetAttribute("BodyRest")
    for _,p in ipairs(model:GetChildren()) do
        if p:IsA("BasePart") then
            local rest=p:GetAttribute("BodyRest")
            if rest then
                local pose=Book.cluePose(species,p.Name,rest,h,body.Size.Z,0.85)
                if pose then p.CFrame=body.CFrame*pose end
            end
        end
    end
    local wiper=model:FindFirstChild("RearWiper")
    if wiper then wiper.CFrame=model.WiperMount.CFrame*CFrame.Angles(0,0,math.rad(-76))*wiper:GetAttribute("HingeRest") end
    if species=="Stretch Limo" then
        -- Face, bow tie and legs follow the stretched nose and tail in the Book picture.
        for _,p in ipairs(model.CreatureFeatures:GetChildren()) do
            local rest=p:GetAttribute("RestPose")
            if rest then p.CFrame=body.CFrame*Book.cluePose(species,p.Name,rest,nil,body.Size.Z,0.85) end
        end
    end
end

function Rig.display(model, pad, species)
    local copy = model:Clone()
    copy.Name = species
    copy:SetAttribute("HuntState", nil)
    local body = copy.Body
    -- Capture a clean, neutral pose, even if this clone came out of a run.
    for _, p in ipairs(copy.CreatureFeatures:GetChildren()) do
        local rest = p:GetAttribute("RestPose")
        -- The preview's limo is stretched, so its face, bow tie and shoes ride out with the nose
        -- and tail; at plain rest they would sit inside the hood.
        if species == "Stretch Limo" then rest = Book.cluePose(species, p.Name, rest, nil, body.Size.Z, 0.85) or rest end
        p.CFrame = body.CFrame * rest
        p.Transparency = 0
    end
    local wiper = copy:FindFirstChild("RearWiper")
    if wiper then
        wiper.CFrame = copy.WiperMount.CFrame * CFrame.Angles(0, 0, math.rad(-76)) * wiper:GetAttribute("HingeRest")
    end
    local scale = math.min(0.43, 8.7 / body.Size.Z)
    copy:ScaleTo(scale)
    -- Stands face every miniature's front toward the garage door, whichever end that is.
    copy.Body.PivotOffset = CFrame.Angles(0, copy:GetAttribute("HeadingOffset") or 0, 0)
    copy:PivotTo(pad.CFrame * CFrame.new(0, pad.Size.Y / 2 + (copy:GetAttribute("StandHeight") or 3.15) * scale, 0) * CFrame.Angles(0, math.pi, 0))
    for _, p in ipairs(copy:GetDescendants()) do
        if p:IsA("BasePart") then
            p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
        end
    end
    copy.Parent = pad.Parent.Displays
    return copy
end

function Rig.horn(tier, hornName)
    local tool = Instance.new("Tool")
    tool.Name = hornName
    tool.ToolTip = "Honk at a parked car"
    tool.CanBeDropped = false
    tool.ManualActivationOnly = true
    tool.Grip = CFrame.Angles(0, math.rad(90), 0)
    local cf = CFrame.new()
    local handle = part(tool, "Handle", Vector3.new(0.48, 0.86, 0.48), cf, ink)
    local function attach(name, size, offset, color, shape)
        local p = part(tool, name, size, offset, color, shape)
        local weld = Instance.new("WeldConstraint")
        weld.Part0, weld.Part1 = handle, p
        weld.Parent = p
    end
    attach("Bulb", Vector3.new(0.88, 0.84, 0.84), CFrame.new(-0.52, 0.25, 0), orange, Enum.PartType.Ball)
    attach("Pipe", Vector3.new(0.95, 0.31, 0.31), CFrame.new(0.16, 0.25, 0), cream, Enum.PartType.Cylinder)
    attach("Bell", Vector3.new(0.36, 0.76, 0.76), CFrame.new(0.70, 0.25, 0), cream, Enum.PartType.Cylinder)
    if tier >= 2 then
        attach("UpperBell", Vector3.new(0.44,0.59,0.59), CFrame.new(.55,.73,0), orange, Enum.PartType.Cylinder)
    end
    if tier == 3 then
        attach("DepotBell", Vector3.new(.48,.88,.88), CFrame.new(.81,.32,.52), Color3.fromRGB(111,212,186), Enum.PartType.Cylinder)
    end
    tool:SetAttribute("HornTier", tier)
    for _, p in ipairs(tool:GetChildren()) do
        if p:IsA("BasePart") then p.Anchored, p.Massless = false, true end
    end
    tool:SetAttribute("CarBlinkHorn", true)
    return tool
end

return Rig
