-- Edit-time builder for the game's chunky voxel ("stud style") look: stepped block silhouettes,
-- raised tile panels, darker under-shading, gold trim and neon accents. Nothing here runs in a
-- live game; it is used from the command bar / Studio tools to build or rebuild scenery.
-- require(game.ServerStorage.StudStyle.VoxelKit:Clone()) to pick up edits without a restart.
local Kit = {}

Kit.Palette = {
	leaf = {Color3.fromRGB(96, 200, 92), Color3.fromRGB(150, 228, 108), Color3.fromRGB(54, 146, 80)},
	teal = {Color3.fromRGB(44, 192, 170), Color3.fromRGB(120, 230, 206), Color3.fromRGB(24, 132, 128)},
	blossom = {Color3.fromRGB(250, 148, 188), Color3.fromRGB(255, 200, 222), Color3.fromRGB(206, 96, 150)},
	autumn = {Color3.fromRGB(252, 188, 62), Color3.fromRGB(255, 226, 120), Color3.fromRGB(222, 128, 46)},
	pine = {Color3.fromRGB(52, 160, 104), Color3.fromRGB(96, 204, 128), Color3.fromRGB(30, 108, 84)},
	trunk = {Color3.fromRGB(132, 88, 58), Color3.fromRGB(166, 116, 76), Color3.fromRGB(94, 62, 44)},
	gold = Color3.fromRGB(255, 196, 52),
	goldDark = Color3.fromRGB(214, 146, 34),
}

local function part(parent, name, size, cf, color, extra)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	-- Tiny pieces (tiles, nubs, bark) don't need shadows; it saves shadow-map work on phones.
	if size.X * size.Y * size.Z < 1 then p.CastShadow = false end
	if extra then for k, v in pairs(extra) do p[k] = v end end
	p.Parent = parent
	return p
end
Kit.part = part

-- One stepped layer: two crossed boxes make an octagon-ish slab, the voxel look of a round shape.
local function slab(parent, name, center, w, d, h, color)
	local cut = 0.68
	part(parent, name, Vector3.new(w, h, d * cut), center, color)
	part(parent, name, Vector3.new(w * cut, h, d), center, color)
end

-- Small raised squares scattered on the side faces of a w x d slab at height y (tile look).
local function sideTiles(parent, center, w, d, h, color, rng, count, tile)
	for _ = 1, count do
		local side = rng:NextInteger(1, 4)
		local along = (rng:NextNumber() - 0.5) * 0.55
		local y = (rng:NextNumber() - 0.5) * math.max(0, h - tile)
		local off
		if side == 1 then off = Vector3.new(w / 2, y, along * d * 0.68)
		elseif side == 2 then off = Vector3.new(-w / 2, y, along * d * 0.68)
		elseif side == 3 then off = Vector3.new(along * w * 0.68, y, d / 2)
		else off = Vector3.new(along * w * 0.68, y, -d / 2) end
		local size = (side <= 2) and Vector3.new(0.24, tile, tile) or Vector3.new(tile, tile, 0.24)
		part(parent, "Tile", size, center * CFrame.new(off), color)
	end
end

-- A round voxel tree. opts: height (top of canopy), palette name, seed, fruit (colour or nil).
-- Every piece overlaps its neighbour, so there is never daylight between parts (about 21 parts).
function Kit.tree(opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 1)
	local pal = Kit.Palette[opts.palette or "leaf"]
	local bark = Kit.Palette.trunk
	local H = opts.height or 12
	local u = H / 12 -- one voxel unit, scaled with the tree
	local m = Instance.new("Model")
	m.Name = opts.name or "Tree"
	local trunkH, tw = H * 0.46, 1.45 * u
	local trunk = part(m, "Trunk", Vector3.new(tw, trunkH, tw), CFrame.new(0, trunkH / 2, 0), bark[1])
	part(m, "Root", Vector3.new(tw * 1.45, 0.7 * u, tw * 1.45), CFrame.new(0, 0.35 * u, 0), bark[3])
	-- bark strips are sunk half into the trunk
	for k = 0, 1 do
		local a = (k * 2 + rng:NextInteger(0, 1)) * math.pi / 2
		part(m, "Bark", Vector3.new(0.45 * u, rng:NextNumber(1, 1.7) * u, 0.24 * u),
			CFrame.new(0, rng:NextNumber(0.25, 0.55) * trunkH, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, tw / 2), bark[2])
	end
	local low = trunkH - 0.9 * u
	local C, D = H - low, H * 0.64
	local layers = { -- width, from, to (fractions), colour
		{0.74, 0.00, 0.26, pal[3]:Lerp(pal[1], 0.15)},
		{1.00, 0.18, 0.58, pal[3]:Lerp(pal[1], 0.75)},
		{0.86, 0.50, 0.81, pal[1]},
		{0.56, 0.74, 1.00, pal[1]:Lerp(pal[2], 0.6)},
	}
	local shape = {}
	for n, layer in layers do
		local w, h = D * layer[1], C * (layer[3] - layer[2])
		local c = CFrame.new(rng:NextNumber(-0.22, 0.22) * u, low + C * (layer[2] + layer[3]) / 2, rng:NextNumber(-0.22, 0.22) * u)
		slab(m, "Leaves", c, w, w * 0.95, h, layer[4])
		shape[n] = {c = c, w = w, h = h}
	end
	-- two puffs, half out of the sides, break the round outline
	local a = rng:NextNumber() * math.pi * 2
	for k = 0, 1 do
		local angle = a + k * (math.pi + rng:NextNumber(-0.6, 0.6))
		local s = D * rng:NextNumber(0.3, 0.36)
		part(m, "Leaves", Vector3.new(s, s * 0.8, s), CFrame.new(math.cos(angle) * D * 0.42, low + C * (0.34 + 0.26 * k), math.sin(angle) * D * 0.42),
			k == 0 and layers[2][4]:Lerp(pal[3], 0.25) or pal[1]:Lerp(pal[2], 0.25))
	end
	-- raised squares, sunk half into a side face of a layer
	local function face(n, side, along, up, size, color, name)
		local s = shape[n]
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		local reach = (side % 2 == 1) and s.w / 2 or s.w * 0.95 / 2
		part(m, name or "Tile", Vector3.new(size, size, 0.34 * u), s.c * turn * CFrame.new(along * s.w * 0.5, up * (s.h - size) * 0.5, reach), color)
	end
	local first = rng:NextInteger(0, 3)
	local bright, dim = layers[2][4]:Lerp(pal[2], 0.55), layers[2][4]:Lerp(pal[3], 0.5)
	-- two squares on each side of the widest layer, one high and bright, one low and darker
	for k = 0, 3 do
		local side = (first + k) % 4
		face(2, side, rng:NextNumber(-0.5, -0.12), rng:NextNumber(0.2, 0.85), D * 0.14, bright)
		face(2, side, rng:NextNumber(0.12, 0.5), rng:NextNumber(-0.85, -0.2), D * 0.11, dim)
	end
	for k = 0, 1 do
		face(3, (first + 1 + k * 2) % 4, rng:NextNumber(-0.35, 0.35), rng:NextNumber(-0.3, 0.7), D * 0.13, pal[2])
		face(1, (first + k * 2) % 4, rng:NextNumber(-0.3, 0.3), 0, D * 0.12, pal[3])
	end
	local top = shape[4]
	for k = -1, 1, 2 do
		part(m, "Tile", Vector3.new(D * (k < 0 and 0.2 or 0.14), 0.36 * u, D * (k < 0 and 0.2 or 0.14)),
			top.c * CFrame.new(k * D * 0.1, top.h / 2 + (k < 0 and 0 or 0.04 * u), k * D * rng:NextNumber(0.04, 0.12)), pal[2])
	end
	if opts.fruit then
		for k = 0, 3 do
			face(2, k, rng:NextNumber(-0.45, 0.45), rng:NextNumber(-0.8, 0.8), 0.7 * u, opts.fruit, "Fruit")
		end
	end
	m.PrimaryPart = trunk
	return m
end

-- A voxel pine: four square tiers that overlap each other and turn 45 degrees each step.
function Kit.pine(opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 1)
	local pal = Kit.Palette[opts.palette or "pine"]
	local bark = Kit.Palette.trunk
	local H = opts.height or 12
	local u = H / 12
	local m = Instance.new("Model")
	m.Name = opts.name or "PineTree"
	local trunk = part(m, "Trunk", Vector3.new(1.2 * u, H * 0.34, 1.2 * u), CFrame.new(0, H * 0.17, 0), bark[1])
	part(m, "Root", Vector3.new(1.8 * u, 0.6 * u, 1.8 * u), CFrame.new(0, 0.3 * u, 0), bark[3])
	local base = H * 0.24
	local step = (H - base - 0.9 * u) / 4
	local th = step * 1.32 -- taller than the spacing, so tiers sink into each other
	local top = 0
	for i = 1, 4 do
		local w = (5.9 - (i - 1) * 1.15) * u
		local y0 = base + step * (i - 1)
		local col = pal[3]:Lerp(pal[1], (i - 1) / 3)
		local c = CFrame.new(0, y0, 0) * CFrame.Angles(0, (i % 2) * math.pi / 4 + rng:NextNumber(-0.07, 0.07), 0)
		part(m, "Leaves", Vector3.new(w, th * 0.5, w), c * CFrame.new(0, th * 0.25, 0), col)
		part(m, "Leaves", Vector3.new(w * 0.68, th * 0.56, w * 0.68), c * CFrame.new(0, th * 0.7, 0), col:Lerp(pal[2], 0.3))
		if i <= 2 then
			for k = 0, 3 do
				local sx, sz = (k % 2 == 0) and 1 or -1, (k < 2) and 1 or -1
				part(m, "Tile", Vector3.new(0.7, 0.34, 0.7) * u, c * CFrame.new(sx * w * 0.37, th * 0.5, sz * w * 0.37), pal[2])
			end
		end
		top = y0 + th * 0.98
	end
	part(m, "Tip", Vector3.new(0.9, 1.3, 0.9) * u, CFrame.new(0, top + 0.4 * u, 0), pal[2])
	m.PrimaryPart = trunk
	return m
end

-- A low voxel bush (two stepped slabs and a few bright tiles), optional flower dots.
function Kit.bush(opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 1)
	local pal = Kit.Palette[opts.palette or "leaf"]
	local s = opts.size or 2
	local m = Instance.new("Model")
	m.Name = opts.name or "Shrub"
	-- An invisible base marks the pivot at ground level.
	m.PrimaryPart = part(m, "Base", Vector3.new(s, 0.1, s), CFrame.new(0, 0.05, 0), pal[3], {Transparency = 1})
	slab(m, "Leaves", CFrame.new(0, s * 0.22, 0), s * 1.25, s * 1.15, s * 0.44, pal[3]:Lerp(pal[1], 0.35))
	slab(m, "Leaves", CFrame.new(0, s * 0.6, 0), s, s * 0.92, s * 0.36, pal[1])
	part(m, "Leaves", Vector3.new(s * 0.5, s * 0.22, s * 0.5), CFrame.new(rng:NextNumber(-0.1, 0.1) * s, s * 0.85, rng:NextNumber(-0.1, 0.1) * s), pal[2])
	if opts.flower then
		for _ = 1, 3 do
			local a = rng:NextNumber() * math.pi * 2
			part(m, "Flower", Vector3.new(0.32, 0.32, 0.32) * s / 2, CFrame.new(math.cos(a) * s * 0.42, s * 0.62, math.sin(a) * s * 0.42), opts.flower)
		end
	end
	return m
end

-- Raised square tiles in a grid on one face of a block part (the panel look on big surfaces).
-- face: Enum.NormalId. opts: cell (stud size of a tile), gap, height, color, margin, skipChance, seed.
function Kit.tiles(target, face, opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 7)
	local parent = opts.parent or target.Parent
	local n = Vector3.FromNormalId(face)
	local s = target.Size
	local ax = math.abs(n.X) > 0.5 and "X" or (math.abs(n.Y) > 0.5 and "Y" or "Z")
	local u, v = (ax == "X") and "Z" or "X", (ax == "Y") and "Z" or "Y"
	local cell, gap, h = opts.cell or 1.2, opts.gap or 0.22, opts.height or 0.12
	local margin = opts.margin or 0.25
	local du, dv = s[u] - margin * 2, s[v] - margin * 2
	local nu, nv = math.max(1, math.floor(du / cell)), math.max(1, math.floor(dv / cell))
	local cu, cv = du / nu, dv / nv
	local made = {}
	local overlap
	if opts.blockers then
		overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Include
		overlap.FilterDescendantsInstances = opts.blockers
	elseif opts.exclude then
		-- anything else in the world blocks a tile (walls that touch, windows, the ground...)
		overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		overlap.FilterDescendantsInstances = opts.exclude
	end
	for i = 1, nu do
		for j = 1, nv do
			if rng:NextNumber() >= (opts.skipChance or 0) then
				local pu = -du / 2 + cu * (i - 0.5)
				local pv = -dv / 2 + cv * (j - 0.5)
				local off = n * (s[ax] / 2 + h / 2 - 0.01)
				off = off + (u == "X" and Vector3.new(pu, 0, 0) or Vector3.new(0, 0, pu))
				off = off + (v == "Y" and Vector3.new(0, pv, 0) or Vector3.new(0, 0, pv))
				local size = Vector3.new(ax == "X" and h or (cu - gap), ax == "Y" and h or (v == "Y" and cv - gap or (u == "X" and cu - gap or cv - gap)), 0)
				if ax == "X" then size = Vector3.new(h, cv - gap, cu - gap)
				elseif ax == "Y" then size = Vector3.new(cu - gap, h, cv - gap)
				else size = Vector3.new(cu - gap, cv - gap, h) end
				local col = opts.color or target.Color:Lerp(Color3.new(1, 1, 1), 0.12)
				if opts.vary then col = col:Lerp(opts.vary, rng:NextNumber() * 0.35) end
				local cf = target.CFrame * CFrame.new(off)
				if not overlap or #workspace:GetPartBoundsInBox(cf, size + Vector3.new(0.05, 0.05, 0.05), overlap) == 0 then
					made[#made + 1] = part(parent, opts.name or "Tile", size, cf, col, opts.props)
				end
			end
		end
	end
	return made
end

-- A gold-framed glowing diamond on a face: cf is the face point, looking out along the normal.
function Kit.gem(parent, cf, size, color)
	local d = cf * CFrame.Angles(0, 0, math.pi / 4)
	part(parent, "GemFrame", Vector3.new(size, size, 0.2), d, Kit.Palette.gold)
	part(parent, "Gem", Vector3.new(size * 0.58, size * 0.58, 0.3), d * CFrame.new(0, 0, -0.06), color, {Material = Enum.Material.Neon})
end

-- A glowing cube that the client makes float, bob and spin (tag FloatCube; HuntSparkle animates it).
function Kit.floatCube(parent, pos, size, color)
	local c = part(parent, "FloatCube", Vector3.new(size, size, size), CFrame.new(pos) * CFrame.Angles(math.pi / 4, math.pi / 4, 0), color, {Material = Enum.Material.Neon, CastShadow = false})
	game:GetService("CollectionService"):AddTag(c, "FloatCube")
	return c
end

-- ===== Cars =====
-- Restyles a hunt car in place: gold trim, glowing lamps, raised tiles on the body panels and a
-- glowing gem badge. It only recolours existing parts and adds new direct children named
-- "StudTile", "GemFrame" and "Gem"; it never moves, renames or removes a part, so clue hinges,
-- rest poses and the creature features keep working (CarRig records the new parts' rest poses
-- like any other, and the Stretch Limo stretches them with its middle).
Kit.CarGold = {Bumper = true, BumperEnd = true, GrilleBar = true, DoorHandle = true, HubCap = true, HubDot = true,
	RearHandle = true, SlideHandle = true, HatchHandle = true, BeltChrome = true, RockerChrome = true, JointTrim = true,
	HoodOrnament = true, MirrorStalk = true, MirrorArm = true, Exhaust = true, LampBezel = true, BeaconBar = true,
	DomeStalk = true, Antenna = true, RackFoot = true}
Kit.CarNeon = {
	Headlamp = Color3.fromRGB(214, 250, 255),
	TailLamp = Color3.fromRGB(255, 64, 96),
	TailAmber = Color3.fromRGB(255, 170, 40),
	Indicator = Color3.fromRGB(255, 170, 40),
	MarkerLamp = Color3.fromRGB(255, 170, 40),
	Beacon = Color3.fromRGB(255, 150, 30),
	CrossingLamp = Color3.fromRGB(255, 72, 72),
}
Kit.CarGem = {
	["Wagback"] = Color3.fromRGB(70, 240, 255),
	["Sneaker Sedan"] = Color3.fromRGB(255, 92, 210),
	["Yawn Van"] = Color3.fromRGB(176, 120, 255),
	["Cone Crab"] = Color3.fromRGB(255, 176, 40),
	["Stretch Limo"] = Color3.fromRGB(255, 70, 170),
	["Busipede"] = Color3.fromRGB(60, 255, 196),
}
local SHELLS = {Shell = true, CabinShell = true, NoseShell = true, TailShell = true}
local function isGlass(name) return name:find("Glass") ~= nil or name == "Windshield" end

function Kit.studCar(model, opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 3)
	local species = model:FindFirstChild("Kind") and model.Kind.Value or ""
	local gemColor = Kit.CarGem[species] or Color3.fromRGB(70, 240, 255)
	for _, p in ipairs(model:GetChildren()) do
		if p.Name == "StudTile" or p.Name == "GemFrame" or p.Name == "Gem" then p:Destroy() end
	end
	local blockers, shells = {}, {}
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			if Kit.CarGold[p.Name] then
				p.Color, p.Material, p.Reflectance = Kit.Palette.gold, Enum.Material.SmoothPlastic, 0.05
			elseif Kit.CarNeon[p.Name] then
				p.Color, p.Material = Kit.CarNeon[p.Name], Enum.Material.Neon
			elseif isGlass(p.Name) then
				p.Color, p.Material, p.Reflectance = Color3.fromRGB(42, 86, 160), Enum.Material.SmoothPlastic, 0.12
			elseif p.Name == "Wheel" or p.Name == "TapWheel" then
				p.Color = Color3.fromRGB(40, 42, 54)
			elseif p.Name == "Hub" or p.Name == "TapHub" then
				p.Color = Color3.fromRGB(236, 238, 246)
			end
			if SHELLS[p.Name] then shells[#shells + 1] = p
			elseif p.Name ~= "Body" and p.Transparency < 0.9 then blockers[#blockers + 1] = p end
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = blockers
	local function free(cf, size)
		return #workspace:GetPartBoundsInBox(cf, size + Vector3.new(0.06, 0.06, 0.06), params) == 0
	end
	local cell, gap, h = opts.cell or 1.1, opts.gap or 0.2, 0.14
	local tiles = {}
	-- Shells are box-shaped for physics, so the box over a van's lower hood is empty air. A
	-- windshield (or rear window) that starts below the shell's top marks such a step: nothing
	-- is tiled beyond it above the glass's bottom edge.
	local bodyCF = model.Body.CFrame
	local cuts = {}
	for _, g in ipairs(model:GetChildren()) do
		if g:IsA("BasePart") and (g.Name == "Windshield" or g.Name == "RearGlass") then
			local r = bodyCF:PointToObjectSpace(g.Position)
			cuts[#cuts + 1] = {z = r.Z, out = r.Z >= 0 and 1 or -1, bottom = r.Y - g.Size.Y / 2}
		end
	end
	local function stepped(shell, cf, size)
		local top = bodyCF:PointToObjectSpace((shell.CFrame * CFrame.new(0, shell.Size.Y / 2, 0)).Position).Y
		local r = bodyCF:PointToObjectSpace(cf.Position)
		for _, c in ipairs(cuts) do
			if top - c.bottom > 0.3 and (r.Z - c.z) * c.out > -0.4 and r.Y + size.Y / 2 > c.bottom - 0.05 then
				return true
			end
		end
		return false
	end
	local function tileFace(shell, axis, sign)
		local s = shell.Size
		local n = (axis == "X" and Vector3.xAxis or Vector3.yAxis) * sign
		local spanA = s.Z - 1.2 -- along the length, clear of the rounded ends
		local spanB = axis == "X" and (s.Y - 0.5) or (s.X - 1.0)
		local na, nb = math.floor(spanA / cell), math.floor(spanB / cell)
		if na < 1 or nb < 1 then return end
		local ca, cb = spanA / na, spanB / nb
		for i = 1, na do
			for j = 1, nb do
				local z = -spanA / 2 + ca * (i - 0.5)
				local b = -spanB / 2 + cb * (j - 0.5)
				local off, size
				if axis == "X" then
					off = Vector3.new(sign * (s.X / 2 + h / 2 - 0.02), b, z)
					size = Vector3.new(h, cb - gap, ca - gap)
				else
					off = Vector3.new(b, s.Y / 2 + h / 2 - 0.02, z)
					size = Vector3.new(cb - gap, h, ca - gap)
				end
				local cf = shell.CFrame * CFrame.new(off)
				if free(cf, size) and not stepped(shell, cf, size) then
					local col = shell.Color:Lerp(Color3.new(1, 1, 1), 0.13 + rng:NextNumber() * 0.06)
					tiles[#tiles + 1] = part(model, "StudTile", size, cf, col)
				end
			end
		end
	end
	for _, shell in ipairs(shells) do
		tileFace(shell, "X", 1)
		tileFace(shell, "X", -1)
		tileFace(shell, "Y", 1)
	end
	-- Roof panels: tiles on the top of every visible block named Roof.
	for _, p in ipairs(model:GetChildren()) do
		if p.Name == "Roof" and p:IsA("Part") and p.Shape == Enum.PartType.Block and p.Transparency < 0.9 then
			local list = Kit.tiles(p, Enum.NormalId.Top, {parent = model, name = "StudTile", cell = cell, gap = gap, height = h, margin = 0.35,
				color = p.Color:Lerp(Color3.new(1, 1, 1), 0.14)})
			for _, t in ipairs(list) do tiles[#tiles + 1] = t end
		end
	end
	-- Gem badge on each side of the main shell: a gold diamond with a glowing centre.
	local main = shells[1]
	if main and not opts.noGem then
		for _, sign in ipairs({1, -1}) do
			local s = main.Size
			for _, z in ipairs({0, -s.Z * 0.18, s.Z * 0.18, -s.Z * 0.3, s.Z * 0.3}) do
				local fs = math.min(1.5, s.Y * 0.55)
				local cf = main.CFrame * CFrame.new(sign * (s.X / 2 + 0.1), 0, z) * CFrame.Angles(math.pi / 4, 0, 0)
				if free(cf, Vector3.new(0.2, fs, fs)) then
					for _, t in ipairs(tiles) do
						if t.Parent and (t.Position - cf.Position).Magnitude < fs * 0.95 then t:Destroy() end
					end
					part(model, "GemFrame", Vector3.new(0.2, fs, fs), cf, Kit.Palette.gold)
					part(model, "Gem", Vector3.new(0.3, fs * 0.58, fs * 0.58), cf * CFrame.new(sign * 0.06, 0, 0), gemColor, {Material = Enum.Material.Neon})
					break
				end
			end
		end
	end
	local count = 0
	for _, t in ipairs(tiles) do if t.Parent then count += 1 end end
	return count
end

return Kit
