-- Dresses a parked car in the Blender-made meshes (Dec 2026). Edit mode only.
-- Meshes are imported from BlinkedCars\export into the folder next to this
-- module (one Model per car plus WheelKit); their names are <Car>__<part>__<material>.
--   local build = require(game.ServerStorage.BlenderCars.Assemble)
--   build(workspace.CarBlinkedLot.ParkedCars.A02)
-- It removes the car's old visible parts and keeps what the game relies on: Body, Kind,
-- CreatureFeatures, the hinges, the wiper mount, the sign plate and the (now invisible) colliders.
local folder = game:GetService("ServerStorage").BlenderCars

local function rgb(r, g, b, material, reflect)
	return {Color3.fromRGB(r, g, b), Enum.Material[material or "SmoothPlastic"], reflect or 0}
end
local PALETTE = {
	teal = rgb(43, 176, 168, nil, 0.06), teal_dark = rgb(24, 106, 108), gold = rgb(255, 192, 46, nil, 0.12),
	purple = rgb(128, 82, 208, nil, 0.06), purple_dark = rgb(78, 48, 138),
	lavender = rgb(152, 134, 226, nil, 0.06), lavender_dark = rgb(100, 86, 166),
	orange = rgb(248, 122, 40, nil, 0.06), orange_dark = rgb(184, 78, 28), pearl = rgb(240, 237, 245, nil, 0.1),
	yellow = rgb(250, 190, 30, nil, 0.06), yellow_dark = rgb(204, 138, 14), cream = rgb(255, 240, 204, nil, 0.04),
	white = rgb(248, 248, 252, nil, 0.04), coral = rgb(255, 90, 108, nil, 0.04), red = rgb(210, 48, 44, nil, 0.04),
	dark = rgb(50, 54, 68), black = rgb(28, 30, 36), seal = rgb(24, 28, 40), tint = rgb(32, 40, 72, nil, 0.28),
	onyx = rgb(30, 32, 46), glass = rgb(44, 96, 178, nil, 0.22), glint = rgb(158, 212, 255, nil, 0.1),
	tire = rgb(34, 36, 46), rim = rgb(232, 236, 246, nil, 0.18), chrome = rgb(198, 208, 226, "Metal", 0.25),
	champagne = rgb(228, 198, 132, "Metal", 0.2), cardboard = rgb(200, 152, 100), tape = rgb(240, 214, 150),
	cone = rgb(255, 104, 30, nil, 0.04), headlamp = rgb(214, 250, 255, "Neon"), taillamp = rgb(255, 56, 90, "Neon"),
	amber = rgb(255, 168, 36, "Neon"), gem = rgb(70, 240, 255, "Neon"),
}
-- Wheel pieces: how far out along the axle each one sits (for a radius 1.5, width 1.2 wheel).
local KITS = {
	sport = {Tire = 0.0017, Disc = -0.035, Rim = 0.41, Cap = 0.505, Whitewall = 0.5875},
	classic = {Tire = 0.0017, Disc = -0.035, Rim = 0.4326, Cap = 0.52, Whitewall = 0.5875},
	rugged = {Tire = 0.0017, Disc = 0.01, Rim = 0.37, Cap = 0.455, Whitewall = 0.6475},
}
local V = Vector3.new
local function wheels(x, y, front, back, radius, width, style, rim, cap, whitewall, tapIndex)
	local list = {{V(x, y, front)}, {V(x, y, back)}, {V(-x, y, front)}, {V(-x, y, back)}}
	for i, w in list do
		w.radius, w.width, w.style, w.rim, w.cap, w.whitewall, w.tap = radius, width, style, rim, cap, whitewall, i == tapIndex
	end
	return list
end
-- anchor: one mesh and where its centre belongs relative to Body; it places the whole import.
local CARS = {
	["Wagback"] = {key = "Wagback", anchor = {"Wagback__Gem__gem", V(0, -0.42, 0)},
		wheels = wheels(3.5, -1.2, 4, -4, 1.45, 1.15, "sport", "rim", "gold", false)},
	["Sneaker Sedan"] = {key = "SneakerSedan", anchor = {"SneakerSedan__Gem__gem", V(0, -0.4, 1.45)},
		wheels = wheels(3.5, -1.2, 4.2, -4.2, 1.45, 1.15, "sport", "rim", "coral", true, 1)},
	["Yawn Van"] = {key = "YawnVan", anchor = {"YawnVan__Gem__gem", V(4.475, 1.7, -1.6)},
		wheels = wheels(3.65, -1.1, 5.3, -5.3, 1.55, 1.25, "sport", "cream", "lavender", false),
		hinge = {"ShutterHinge", "lavender_dark"}},
	["Cone Crab"] = {key = "ConeCrab", anchor = {"ConeCrab__Gem__gem", V(0, 2.6, -2.4)},
		wheels = wheels(3.7, -1.1, 5.3, -5.3, 1.55, 1.35, "rugged", "rim", "orange", false),
		clones = {{"ConeRight__black", "ConeLeft__black", V(2.05, 4.5, -1)}, {"ConeRight__cone", "ConeLeft__cone", V(2.05, 6.07, -1)},
			{"ConeRight__white", "ConeLeft__white", V(2.05, 6.125, -1)}}},
	["Stretch Limo"] = {key = "StretchLimo", anchor = {"StretchLimo__Fold1__dark", V(0, 0.53, -3.45)},
		wheels = wheels(3.75, -1.2, 7, -7, 1.45, 1.15, "classic", "chrome", "champagne", true), clones = {}},
	["Busipede"] = {key = "Busipede", anchor = {"Busipede__Headlamp__headlamp", V(0, 0.12, 10.32)},
		wheels = wheels(3.65, -1.1, 6.6, -5.6, 1.55, 1.3, "rugged", "rim", "yellow", false),
		hinge = {"SignHinge", "dark"}},
}
do
	local limo = CARS["Stretch Limo"].clones
	for i, z in {-2.1, -0.7, 0.7, 2.1, 3.45} do
		table.insert(limo, {"Fold" .. (i + 1) .. "__dark", "Fold1__dark", V(0, 0.53, z)})
	end
	local mid = {champagne = 0.05, chrome = -0.44, onyx = 2.85, pearl = 0.48, seal = 1.59, tint = 1.576}
	for index, z in {[1] = -2.8, [2] = -1.4, [4] = 1.4, [5] = 2.8} do
		for mat, y in mid do
			-- Mid1 and Mid5 have no pearl piece of their own shape: theirs are exported.
			if not (mat == "pearl" and (index == 1 or index == 5)) then
				table.insert(limo, {"Mid" .. index .. "__" .. mat, "Mid3__" .. mat, V(0, y, z)})
			end
		end
	end
end

-- Each mesh comes out of the importer turned half round. Studio may also turn the whole imported
-- model (to face the editor camera), so places are read in the import's own frame, not the world's.
local FLIP = CFrame.Angles(0, math.pi, 0)

local KEEP = {Body = true, ShutterHinge = true, SignHinge = true, SignPlate = true}
local COLLIDERS = {Shell = true, Cabin = true, Bumper = true, NoseShell = true, CabinShell = true, TailShell = true, WiperMount = true}
-- Clue parts that stick out of the body keep answering raycasts, as the old ones did.
local QUERY = {ConeLeft = true, ConeRight = true, StopSign = true, Shutter = true}

local function meshes(model)
	local found = {}
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then found[d.Name] = d end
	end
	return found
end

local function dress(source, name, material, cf, size)
	local paint = assert(PALETTE[material], "no colour called " .. tostring(material))
	local p = source:Clone()
	p.Name = name
	if size then p.Size = size end
	p.CFrame = cf
	p.Color, p.Material, p.Reflectance = paint[1], paint[2], paint[3]
	p.Transparency = 0
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = true, false, false, QUERY[name] == true, true
	p.CastShadow = math.max(p.Size.X, p.Size.Y, p.Size.Z) > 1.2
	return p
end

return function(car)
	local species = car.Kind.Value
	local spec = assert(CARS[species], species)
	local body = car.Body
	local imported = meshes(folder[spec.key])
	local kit = meshes(folder.WheelKit)
	local anchor = assert(imported[spec.anchor[1]], spec.anchor[1])
	local frame = CFrame.new(anchor.Position) * (anchor.CFrame.Rotation * FLIP:Inverse())

	-- The stop sign's lettering moves to the new red face.
	local letters = {}
	local signCenter
	for _, c in car:GetChildren() do
		if c.Name == "StopSign" then
			for _, g in c:GetChildren() do
				if g:IsA("SurfaceGui") then
					table.insert(letters, {gui = g:Clone(), normal = c.CFrame:VectorToWorldSpace(Vector3.FromNormalId(g.Face))})
				end
			end
		end
	end

	for _, c in car:GetChildren() do
		if c:IsA("BasePart") then
			if COLLIDERS[c.Name] then
				c.Transparency, c.CastShadow = 1, false
			elseif not KEEP[c.Name] then
				c:Destroy()
			end
		end
	end
	if spec.hinge then
		local h = car:FindFirstChild(spec.hinge[1])
		if h then h.Color, h.Material = PALETTE[spec.hinge[2]][1], Enum.Material.SmoothPlastic end
	end

	local function add(p)
		p:SetAttribute("BodyRest", body.CFrame:ToObjectSpace(p.CFrame))
		p.Parent = car
		return p
	end
	local count = 0
	for name, source in imported do
		local part, material = name:match("^%a+__(%w+)__([%w_]+)$")
		assert(part, name)
		local cf = body.CFrame * CFrame.new(spec.anchor[2]) * frame:ToObjectSpace(source.CFrame)
		add(dress(source, part, material, cf))
		count += 1
	end
	for _, clone in spec.clones or {} do
		local source = assert(imported[spec.key .. "__" .. clone[2]], clone[2])
		local part, material = clone[1]:match("^(%w+)__([%w_]+)$")
		add(dress(source, part, material, body.CFrame * CFrame.new(clone[3]) * FLIP))
		count += 1
	end

	for _, w in spec.wheels do
		local pos = w[1]
		local s, sx = w.radius / 1.5, w.width / 1.2
		local turn = pos.X < 0 and CFrame.Angles(0, math.pi, 0) or CFrame.new()
		for piece, out in KITS[w.style] do
			if piece ~= "Whitewall" or w.whitewall then
				local source
				for name, mesh in kit do
					if name:find("^Kit_" .. w.style .. "__" .. piece .. "__") then source = mesh end
				end
				assert(source, w.style .. " " .. piece)
				local material = ({Tire = "tire", Disc = "dark", Whitewall = "white", Rim = w.rim, Cap = w.cap})[piece]
				local inner = piece == "Rim" or piece == "Cap"
				local name = (w.tap and "Tap" or "") .. (inner and "Hub" or "Wheel")
				local cf = body.CFrame * CFrame.new(pos) * turn * CFrame.new(out * sx, 0, 0) * FLIP
				local size = Vector3.new(source.Size.X * sx, source.Size.Y * s, source.Size.Z * s)
				add(dress(source, name, material, cf, size))
				count += 1
			end
		end
		-- The tapping wheel is several meshes: they tip together about the axle.
		if w.tap then car:SetAttribute("TapPivot", pos) end
	end

	if #letters > 0 then
		for _, c in car:GetChildren() do
			if c.Name == "StopSign" and c.Color == PALETTE.red[1] then
				for _, entry in letters do
					for _, face in Enum.NormalId:GetEnumItems() do
						if c.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face)):Dot(entry.normal) > 0.9 then
							entry.gui.Face = face
							entry.gui.Parent = c
							break
						end
					end
				end
			end
		end
	end
	car:SetAttribute("BlenderCar", true)
	return count
end
