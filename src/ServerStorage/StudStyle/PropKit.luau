-- Edit-time builders for map props in the stud style (Dec 2026). Each returns a Model whose
-- pivot is at ground level in the middle of its footprint, with its front facing +Z.
--   local Props = require(game.ServerStorage.StudStyle.PropKit:Clone())
--   local m = Props.bench() ; m:PivotTo(CFrame.new(x, groundY, z)) ; m.Parent = somewhere
-- Neighbouring pieces overlap on purpose, so nothing shows daylight between parts
-- (check with require(game.ServerStorage.StudStyle.GapCheck:Clone())()).
local CS = game:GetService("CollectionService")
local Kit = require(game:GetService("ServerStorage").StudStyle.VoxelKit:Clone())

local V, C = Vector3.new, Color3.fromRGB
local col = {
	teal = C(38, 160, 150), tealDark = C(26, 116, 114), gold = C(255, 196, 52), goldDark = C(222, 150, 30),
	coral = C(255, 122, 92), cream = C(252, 240, 214), white = C(248, 248, 252), wood = C(186, 122, 70),
	woodLight = C(214, 150, 88), dark = C(50, 54, 68), metal = C(196, 206, 224), red = C(228, 66, 70),
	redDark = C(170, 40, 52), blue = C(62, 132, 232), water = C(96, 205, 255), pink = C(255, 150, 190),
	mint = C(150, 232, 196), choc = C(140, 88, 62), waffle = C(226, 168, 90), purple = C(140, 106, 214),
	glass = C(44, 96, 178), neonCyan = C(70, 240, 255), neonPink = C(255, 92, 210), green = C(86, 196, 92),
}

local Props = {colors = col}

local function model(name)
	local m = Instance.new("Model")
	m.Name = name
	m.WorldPivot = CFrame.identity
	return m
end
local function box(m, name, color, sx, sy, sz, x, y, z, extra)
	return Kit.part(m, name, V(sx, sy, sz), CFrame.new(x, y, z), color, extra)
end
local SOLID = {CanCollide = true}
local function solid(color) return {CanCollide = true} end
-- upright cylinder / ball
local function drum(m, name, color, diameter, height, x, y, z, extra)
	local p = Kit.part(m, name, V(height, diameter, diameter), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2), color, extra)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function ball(m, name, color, diameter, x, y, z, extra)
	local p = Kit.part(m, name, V(diameter, diameter, diameter), CFrame.new(x, y, z), color, extra)
	p.Shape = Enum.PartType.Ball
	return p
end
-- a thin bar from one point to another
local function bar(m, name, color, thick, a, b, extra)
	return Kit.part(m, name, V(thick, thick, (b - a).Magnitude + thick * 0.8), CFrame.lookAt((a + b) / 2, b), color, extra)
end
local function words(part, face, text, color, stroke)
	local g = Instance.new("SurfaceGui")
	g.Name = "Lettering"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 0.35
	local t = Instance.new("TextLabel")
	t.Name = "Label"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(0.92, 0.84)
	t.Position = UDim2.fromScale(0.04, 0.08)
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color
	if stroke then
		local s = Instance.new("UIStroke")
		s.Color = stroke
		s.Thickness = 2
		s.Parent = t
	end
	t.Parent = g
	g.Parent = part
end
local function bulb(m, x, y, z, step)
	local lit, dim = C(255, 250, 225), C(214, 168, 92)
	local b = box(m, "Bulb", step == 0 and lit or dim, 0.34, 0.34, 0.34, x, y, z, {Material = Enum.Material.Neon, CastShadow = false})
	b:SetAttribute("Step", step)
	b:SetAttribute("Lit", lit)
	b:SetAttribute("Dim", dim)
	CS:AddTag(b, "MarqueeBulb")
	return b
end

function Props.bench()
	local m = model("Bench")
	for _, x in {-2.35, 2.35} do
		box(m, "Leg", col.tealDark, 0.42, 1.45, 0.42, x, 0.72, 0.5)
		box(m, "Leg", col.tealDark, 0.42, 3.25, 0.42, x, 1.62, -0.62)
		box(m, "Arm", col.tealDark, 0.52, 0.3, 1.7, x, 2.28, 0.02)
		box(m, "ArmPost", col.tealDark, 0.3, 0.85, 0.3, x, 1.85, 0.55)
		box(m, "Stud", col.gold, 0.34, 0.2, 0.34, x, 2.48, 0.6)
		box(m, "Stud", col.gold, 0.3, 0.2, 0.3, x, 3.3, -0.62)
	end
	for i, z in {-0.42, 0.08, 0.58} do
		box(m, "Seat", i == 2 and col.woodLight or col.wood, 5, 0.28, 0.46, 0, 1.46, z, solid())
	end
	for i, y in {2.0, 2.54, 3.04} do
		box(m, "Back", i == 2 and col.woodLight or col.wood, 5, 0.42, 0.24, 0, y, -0.38)
	end
	return m
end

function Props.cart()
	local m = model("Cart")
	local s = col.metal
	for _, x in {-0.78, 0.78} do
		for _, z in {-0.95, 0.95} do
			local w = box(m, "Wheel", col.dark, 0.3, 0.6, 0.6, x, 0.3, z)
			w.Shape = Enum.PartType.Cylinder
			bar(m, "Upright", s, 0.16, V(x, 0.45, z), V(x * 1.04, 1.45, z))
		end
		bar(m, "Frame", s, 0.18, V(x, 0.62, -0.95), V(x, 0.62, 0.95))
	end
	bar(m, "Frame", s, 0.18, V(-0.78, 0.62, 0.95), V(0.78, 0.62, 0.95))
	box(m, "Floor", s, 1.8, 0.14, 2.4, 0, 1.45, 0)
	-- basket: two rails round the top and middle, then the wires
	for _, y in {2.0, 2.58} do
		local t = y > 2.3 and 0.2 or 0.11
		for _, x in {-0.94, 0.94} do bar(m, "Basket", s, t, V(x, y, -1.26), V(x, y, 1.26)) end
		for _, z in {-1.26, 1.26} do bar(m, "Basket", s, t, V(-0.94, y, z), V(0.94, y, z)) end
	end
	for _, x in {-0.94, 0.94} do
		for _, z in {-1.26, -0.63, 0, 0.63, 1.26} do bar(m, "Wire", s, 0.1, V(x * 0.93, 1.45, z * 0.96), V(x, 2.58, z)) end
	end
	for _, z in {-1.26, 1.26} do
		for _, x in {-0.4, 0.4} do bar(m, "Wire", s, 0.1, V(x, 1.45, z * 0.94), V(x, 2.58, z)) end
	end
	box(m, "Flap", col.coral, 1.5, 0.62, 0.12, 0, 2.22, 1.2)
	for _, x in {-0.86, 0.86} do bar(m, "Handle", s, 0.16, V(x, 2.55, 1.2), V(x, 2.95, 1.7)) end
	bar(m, "Grip", col.red, 0.3, V(-0.95, 2.95, 1.7), V(0.95, 2.95, 1.7))
	return m
end

function Props.vending(color, title)
	local m = model("VendingMachine")
	color = color or col.red
	box(m, "Base", col.dark, 3.3, 0.45, 2.2, 0, 0.22, 0, solid())
	box(m, "Body", color, 3.1, 5.4, 2.0, 0, 3.0, 0, solid())
	box(m, "Window", col.dark, 2.05, 3.3, 0.16, -0.38, 3.55, 1.02)
	local drinks = {col.neonCyan, col.gold, col.neonPink, col.green}
	for row = 0, 2 do
		local y = 2.55 + row * 1.0
		box(m, "Shelf", col.metal, 2.05, 0.12, 0.26, -0.38, y - 0.4, 1.06)
		for i = 0, 2 do
			box(m, "Drink", drinks[(row + i) % 4 + 1], 0.4, 0.66, 0.16, -1.0 + i * 0.62, y - 0.04, 1.12)
		end
	end
	box(m, "Panel", col.cream, 0.7, 2.0, 0.16, 1.06, 3.4, 1.04)
	box(m, "Screen", col.neonCyan, 0.5, 0.34, 0.1, 1.06, 4.1, 1.14, {Material = Enum.Material.Neon})
	for r = 0, 2 do
		for i = 0, 1 do box(m, "Key", col.dark, 0.18, 0.18, 0.1, 0.93 + i * 0.26, 3.55 - r * 0.3, 1.14) end
	end
	box(m, "CoinSlot", col.gold, 0.34, 0.16, 0.12, 1.06, 2.6, 1.14)
	box(m, "Flap", col.dark, 2.05, 0.6, 0.18, -0.38, 1.2, 1.03)
	box(m, "FlapLip", col.metal, 2.15, 0.14, 0.3, -0.38, 1.55, 1.06)
	local head = box(m, "Header", col.gold, 3.35, 0.9, 2.25, 0, 6.1, 0)
	words(head, Enum.NormalId.Back, title or "FIZZ", col.redDark)
	box(m, "Cap", color, 2.5, 0.3, 1.6, 0, 6.65, 0)
	return m
end

function Props.gumball()
	local m = model("GumballMachine")
	box(m, "Base", col.redDark, 1.9, 0.35, 1.9, 0, 0.18, 0, solid())
	box(m, "Stem", col.red, 0.8, 1.5, 0.8, 0, 1.05, 0, solid())
	box(m, "Collar", col.red, 1.9, 0.75, 1.9, 0, 2.1, 0, solid())
	box(m, "Chute", col.metal, 0.7, 0.45, 0.22, 0, 2.05, 0.98)
	box(m, "Knob", col.gold, 0.3, 0.3, 0.24, 0, 2.35, 0.99)
	local balls = {col.neonCyan, col.gold, col.neonPink, col.green, col.purple, col.coral}
	local spots = {
		V(-0.5, 2.7, -0.4), V(0.45, 2.7, -0.45), V(0.5, 2.7, 0.45), V(-0.45, 2.7, 0.5), V(0, 2.75, 0),
		V(-0.55, 3.1, 0.1), V(0.55, 3.12, 0), V(0, 3.1, 0.55), V(0.05, 3.15, -0.5), V(0, 3.25, 0.05),
		V(-0.3, 3.55, -0.2), V(0.35, 3.55, 0.25),
	}
	for i, at in spots do ball(m, "Gum", balls[(i - 1) % #balls + 1], 0.55, at.X, at.Y, at.Z) end
	ball(m, "Globe", col.white, 2.35, 0, 3.4, 0, {Transparency = 0.68, Material = Enum.Material.Glass})
	box(m, "Lid", col.red, 1.25, 0.42, 1.25, 0, 4.62, 0)
	box(m, "Top", col.gold, 0.42, 0.34, 0.42, 0, 4.94, 0)
	return m
end

function Props.fountain()
	local m = model("Fountain")
	local r = 7
	local side = 2 * r * math.tan(math.pi / 8)
	drum(m, "Floor", col.tealDark, r * 2.02, 0.3, 0, 0.15, 0)
	drum(m, "Water", col.water, r * 1.98, 0.8, 0, 0.62, 0, {Transparency = 0.12, Reflectance = 0.08})
	for i = 0, 7 do
		local turn = CFrame.Angles(0, i * math.pi / 4, 0)
		Kit.part(m, "Wall", V(side + 0.3, 1.5, 0.95), turn * CFrame.new(0, 0.75, r), col.cream, solid())
		Kit.part(m, "Rim", V(side + 0.55, 0.32, 1.3), turn * CFrame.new(0, 1.58 + (i % 2) * 0.015, r), col.gold)
		Kit.part(m, "Tile", V(side * 0.5, 0.7, 0.2), turn * CFrame.new(0, 0.75, r + 0.52), col.teal)
		Kit.part(m, "Gem", V(0.55, 0.55, 0.2), turn * CFrame.new(0, 0.75, r + 0.64) * CFrame.Angles(0, 0, math.pi / 4),
			col.neonCyan, {Material = Enum.Material.Neon})
	end
	box(m, "Plinth", col.teal, 3, 2.6, 3, 0, 1.4, 0, solid())
	drum(m, "Bowl", col.cream, 6.4, 0.6, 0, 2.95, 0)
	drum(m, "BowlRim", col.gold, 6.8, 0.22, 0, 3.28, 0)
	drum(m, "Pool", col.water, 6.0, 0.2, 0, 3.4, 0, {Transparency = 0.1})
	box(m, "Column", col.teal, 1.4, 2.6, 1.4, 0, 4.5, 0)
	drum(m, "TopBowl", col.cream, 3.5, 0.55, 0, 5.9, 0)
	drum(m, "TopRim", col.gold, 3.8, 0.2, 0, 6.2, 0)
	box(m, "Spout", col.gold, 0.8, 1.0, 0.8, 0, 6.7, 0)
	Kit.part(m, "Crown", V(0.95, 0.95, 0.95), CFrame.new(0, 7.5, 0) * CFrame.Angles(math.pi / 4, 0, math.pi / 4),
		col.neonCyan, {Material = Enum.Material.Neon})
	-- pouring water: curved ribbons from each bowl into the one below
	local function arc(angle, r0, y0, r1, y1, lift, thick)
		local dir = V(math.cos(angle), 0, math.sin(angle))
		local last
		for i = 0, 5 do
			local t = i / 5
			local at = dir * (r0 + (r1 - r0) * t) + V(0, y0 + (y1 - y0) * t * t + math.sin(t * math.pi) * lift, 0)
			if last then bar(m, "Stream", col.water, thick, last, at, {Transparency = 0.3, CastShadow = false}) end
			last = at
		end
	end
	for i = 0, 5 do arc(i * math.pi / 3, 1.7, 6.2, 3.0, 3.45, 0.5, 0.22) end
	for i = 0, 7 do arc(i * math.pi / 4 + math.pi / 8, 3.25, 3.35, 5.2, 1.0, 0.7, 0.26) end
	local spray = box(m, "SprayPoint", col.water, 0.2, 0.2, 0.2, 0, 7.2, 0, {Transparency = 1})
	local e = Instance.new("ParticleEmitter")
	e.Name = "Spray"
	e.Rate = 22
	e.Lifetime = NumberRange.new(0.8, 1.2)
	e.Speed = NumberRange.new(7, 10)
	e.SpreadAngle = Vector2.new(22, 22)
	e.Acceleration = V(0, -22, 0)
	e.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.15)})
	e.Color = ColorSequence.new(C(210, 245, 255))
	e.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 0.8)})
	e.LightEmission = 0.4
	e.Parent = spray
	return m
end

function Props.iceCream()
	local m = model("IceCreamCart")
	for _, z in {-1.55, 1.55} do
		local w = Kit.part(m, "Wheel", V(0.45, 1.9, 1.9), CFrame.new(-1.5, 0.95, z) * CFrame.Angles(0, math.pi / 2, 0), col.dark)
		w.Shape = Enum.PartType.Cylinder
		local h = Kit.part(m, "Hub", V(0.6, 0.7, 0.7), CFrame.new(-1.5, 0.95, z * 1.01) * CFrame.Angles(0, math.pi / 2, 0), col.gold)
		h.Shape = Enum.PartType.Cylinder
	end
	box(m, "Stand", col.dark, 0.4, 1.0, 0.4, 2.0, 0.5, 0)
	box(m, "Body", col.pink, 5.2, 2.3, 2.8, 0, 2.05, 0, solid())
	box(m, "Trim", col.white, 5.35, 0.3, 2.95, 0, 1.05, 0)
	box(m, "Counter", col.cream, 5.6, 0.34, 3.2, 0, 3.32, 0, solid())
	for _, x in {-1.7, 0, 1.7} do box(m, "Tile", col.white, 1.0, 1.0, 0.2, x, 2.05, -1.46) end
	local sign = box(m, "Sign", col.white, 4.4, 1.25, 0.24, 0, 2.1, 1.48)
	words(sign, Enum.NormalId.Back, "ICE CREAM", col.coral, col.redDark)
	box(m, "Handle", col.metal, 1.2, 0.18, 0.18, 3.1, 2.9, -0.9)
	box(m, "Handle", col.metal, 1.2, 0.18, 0.18, 3.1, 2.9, 0.9)
	box(m, "Grip", col.red, 0.28, 0.28, 2.1, 3.7, 2.9, 0)
	for _, x in {-2.4, 2.4} do box(m, "Post", col.gold, 0.3, 3.3, 0.3, x, 5.0, -1.1) end
	for i = 0, 5 do
		local x = -2.75 + i * 1.1
		local c = i % 2 == 0 and col.coral or col.white
		box(m, "Canopy", c, 1.12, 0.34, 3.6, x, 6.7 + (i % 2) * 0.012, -0.2)
		box(m, "Fringe", c, 0.78, 0.5, 0.2, x, 6.35, 1.52)
	end
	for i, d in {0.45, 0.8, 1.15, 1.5} do
		box(m, "Cone", col.waffle, d, 0.5, d, 0, 6.66 + i * 0.42, -0.2)
	end
	ball(m, "Scoop", col.choc, 1.9, 0, 9.1, -0.2)
	ball(m, "Scoop", col.mint, 1.65, 0, 10.2, -0.2)
	ball(m, "Scoop", col.pink, 1.35, 0, 11.1, -0.2)
	ball(m, "Cherry", col.red, 0.55, 0.05, 11.9, -0.2)
	return m
end

function Props.busStop()
	local m = model("BusStop")
	for _, x in {-3.7, 3.7} do
		box(m, "Post", col.tealDark, 0.4, 5.8, 0.4, x, 2.9, -1.3, solid())
		box(m, "Post", col.tealDark, 0.35, 5.8, 0.35, x, 2.9, 1.3, solid())
		box(m, "Side", col.water, 0.14, 3.4, 2.5, x, 3.0, 0, {Transparency = 0.55, CanCollide = true})
	end
	box(m, "Wall", col.water, 7.4, 3.4, 0.14, 0, 3.0, -1.3, {Transparency = 0.55, CanCollide = true})
	for _, y in {1.3, 4.7} do box(m, "Rail", col.teal, 7.7, 0.24, 0.26, 0, y, -1.3) end
	box(m, "Roof", col.gold, 8.6, 0.45, 3.7, 0, 5.95, 0)
	box(m, "RoofTop", col.coral, 7.6, 0.35, 2.9, 0, 6.3, 0)
	for _, x in {-2.4, 2.4} do box(m, "SeatLeg", col.tealDark, 0.3, 1.3, 0.8, x, 0.65, -0.75) end
	box(m, "Seat", col.wood, 6.2, 0.3, 1.1, 0, 1.4, -0.8, solid())
	box(m, "Pole", col.metal, 0.25, 5.2, 0.25, 5.1, 2.6, 1.3)
	box(m, "Foot", col.tealDark, 0.8, 0.3, 0.8, 5.1, 0.15, 1.3)
	local sign = box(m, "Sign", col.blue, 1.7, 1.7, 0.26, 5.1, 5.6, 1.3)
	words(sign, Enum.NormalId.Back, "BUS", col.white)
	words(sign, Enum.NormalId.Front, "BUS", col.white)
	return m
end

function Props.picnic(accent)
	local m = model("PicnicTable")
	accent = accent or col.coral
	box(m, "Foot", col.dark, 1.4, 0.25, 1.4, 0, 0.12, 0)
	box(m, "Pole", col.metal, 0.3, 6.6, 0.3, 0, 3.3, 0, solid())
	box(m, "Top", col.woodLight, 3.8, 0.3, 3.8, 0, 2.4, 0, solid())
	box(m, "TopTrim", col.wood, 4.0, 0.14, 4.0, 0, 2.22, 0)
	for _, z in {-2.8, 2.8} do
		box(m, "Seat", col.wood, 3.8, 0.28, 1.1, 0, 1.4, z, solid())
		for _, x in {-1.4, 1.4} do
			box(m, "SeatLeg", col.tealDark, 0.3, 1.35, 0.8, x, 0.67, z)
			box(m, "Brace", col.tealDark, 0.3, 0.24, math.abs(z), x, 0.7, z / 2)
		end
	end
	for _, x in {-1.4, 1.4} do box(m, "TableLeg", col.tealDark, 0.3, 2.3, 0.3, x, 1.15, 0) end
	for i, w in {7.4, 5.7, 3.9, 2.0} do
		box(m, "Shade", i % 2 == 1 and accent or col.cream, w, 0.42, w, 0, 5.7 + i * 0.38, 0)
	end
	for i = 0, 3 do
		local turn = CFrame.Angles(0, i * math.pi / 2, 0)
		for _, x in {-2.7, -0.9, 0.9, 2.7} do
			Kit.part(m, "Fringe", V(1.1, 0.5, 0.2), turn * CFrame.new(x, 5.82, 3.62), (x == -0.9 or x == 2.7) and col.cream or accent)
		end
	end
	box(m, "Knob", col.gold, 0.55, 0.45, 0.55, 0, 7.5, 0)
	return m
end

function Props.hydrant()
	local m = model("Hydrant")
	box(m, "Base", col.redDark, 1.4, 0.3, 1.4, 0, 0.15, 0)
	drum(m, "Barrel", col.red, 1.0, 1.7, 0, 1.1, 0, solid())
	drum(m, "Collar", col.gold, 1.3, 0.26, 0, 1.95, 0)
	ball(m, "Dome", col.red, 1.05, 0, 2.05, 0)
	box(m, "Nut", col.gold, 0.3, 0.3, 0.3, 0, 2.68, 0)
	box(m, "Nozzle", col.red, 1.7, 0.52, 0.52, 0, 1.3, 0)
	for _, x in {-0.88, 0.88} do box(m, "Cap", col.gold, 0.18, 0.62, 0.62, x, 1.3, 0) end
	box(m, "Front", col.gold, 0.55, 0.55, 0.3, 0, 1.3, 0.56)
	return m
end

function Props.mailbox()
	local m = model("Mailbox")
	box(m, "Foot", col.dark, 0.9, 0.25, 0.9, 0, 0.12, 0)
	box(m, "Post", col.dark, 0.4, 2.2, 0.4, 0, 1.2, 0, solid())
	box(m, "Box", col.blue, 1.5, 1.2, 2.1, 0, 2.8, 0, solid())
	local top = Kit.part(m, "Lid", V(2.1, 1.5, 1.5), CFrame.new(0, 3.4, 0) * CFrame.Angles(0, math.pi / 2, 0), col.blue)
	top.Shape = Enum.PartType.Cylinder
	box(m, "Slot", col.dark, 0.9, 0.16, 0.16, 0, 3.35, 1.06)
	box(m, "Label", col.white, 1.0, 0.5, 0.14, 0, 2.75, 1.08)
	box(m, "FlagArm", col.red, 0.18, 1.3, 0.18, 0.82, 3.4, -0.6)
	box(m, "Flag", col.red, 0.14, 0.55, 0.8, 0.82, 3.85, -0.25)
	return m
end

-- An arch for the driveway: posts at x = +-half, lettering on the front and back.
function Props.arch(half, title)
	local m = model("WelcomeArch")
	half = half or 9.6
	for _, x in {-half, half} do
		box(m, "Foot", col.cream, 2.4, 1.0, 2.4, x, 0.5, 0, solid())
		box(m, "Post", col.teal, 1.5, 11, 1.5, x, 6.3, 0, solid())
		for _, y in {2.4, 5.8, 9.2} do box(m, "Band", col.gold, 1.8, 0.5, 1.8, x, y, 0) end
		box(m, "Cap", col.gold, 2.2, 0.6, 2.2, x, 14.9, 0)
		local balloons = {col.coral, col.neonCyan, col.gold, col.pink, col.purple}
		for i, at in {V(0, 15.95, 0), V(-0.95, 16.75, 0.3), V(0.9, 16.95, -0.25), V(0.05, 17.85, 0.2), V(-0.1, 16.85, -0.7)} do
			ball(m, "Balloon", balloons[i], 1.7, x + at.X, at.Y, at.Z)
		end
	end
	local beam = box(m, "Beam", col.cream, half * 2 + 1.2, 3.2, 1.3, 0, 13.0, 0)
	words(beam, Enum.NormalId.Back, title or "BLINKWOOD", col.tealDark, col.white)
	words(beam, Enum.NormalId.Front, title or "BLINKWOOD", col.tealDark, col.white)
	for _, y in {11.35, 14.65} do box(m, "Edge", col.coral, half * 2 + 1.6, 0.4, 1.6, 0, y, 0) end
	local n = 0
	for x = -half + 1.4, half - 1.4, 1.5 do
		for _, z in {-0.9, 0.9} do
			bulb(m, x, 11.35, z, n % 3)
			bulb(m, x, 14.65, z, n % 3)
		end
		n += 1
	end
	return m
end

return Props
