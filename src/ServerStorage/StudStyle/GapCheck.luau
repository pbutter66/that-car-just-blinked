-- Edit-time check: lists scenery that touches neither the ground nor anything resting on it.
-- require(game.ServerStorage.StudStyle.GapCheck:Clone())()  -> text report
-- Floating cubes (and other things meant to hover) are skipped by name.
local MEANT_TO_FLOAT = {FloatCube = true}
local GROUND = {Grass = true, Asphalt = true, Baseplate = true, Sidewalk = true, Hill = true, Driveway = true,
	Sidewalk_West = true, Sidewalk_East = true, Sidewalk_South = true}
local TOL = 0.025

return function(limit)
	local parts = {}
	local cars = workspace.CarBlinkedLot.ParkedCars
	for _, d in workspace:GetDescendants() do
		if d:IsA("BasePart") and not d:IsA("Terrain") and d.Transparency < 0.9 and not d:IsDescendantOf(cars) then
			table.insert(parts, d)
		end
	end
	local N = #parts
	local info = table.create(N)
	for i, p in parts do
		local cf, s = p.CFrame, p.Size / 2
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local e = Vector3.new(
			math.abs(r.X)*s.X + math.abs(u.X)*s.Y + math.abs(l.X)*s.Z,
			math.abs(r.Y)*s.X + math.abs(u.Y)*s.Y + math.abs(l.Y)*s.Z,
			math.abs(r.Z)*s.X + math.abs(u.Z)*s.Y + math.abs(l.Z)*s.Z)
		info[i] = {c = cf.Position, e = e, h = s, ax = {r, u, -l}}
		if i % 5000 == 0 then task.wait() end
	end
	local function touch(a, b)
		local d = b.c - a.c
		if math.abs(d.X) > a.e.X + b.e.X + TOL or math.abs(d.Y) > a.e.Y + b.e.Y + TOL or math.abs(d.Z) > a.e.Z + b.e.Z + TOL then return false end
		local A, B = a.ax, b.ax
		local ha, hb = {a.h.X + TOL/2, a.h.Y + TOL/2, a.h.Z + TOL/2}, {b.h.X + TOL/2, b.h.Y + TOL/2, b.h.Z + TOL/2}
		local function separated(L)
			if L.Magnitude < 1e-4 then return false end
			local ra = math.abs(A[1]:Dot(L))*ha[1] + math.abs(A[2]:Dot(L))*ha[2] + math.abs(A[3]:Dot(L))*ha[3]
			local rb = math.abs(B[1]:Dot(L))*hb[1] + math.abs(B[2]:Dot(L))*hb[2] + math.abs(B[3]:Dot(L))*hb[3]
			return math.abs(d:Dot(L)) > ra + rb
		end
		for i = 1, 3 do if separated(A[i]) or separated(B[i]) then return false end end
		for i = 1, 3 do for j = 1, 3 do if separated(A[i]:Cross(B[j])) then return false end end end
		return true
	end
	local parent = table.create(N)
	for i = 1, N do parent[i] = i end
	local function find(x) while parent[x] ~= x do parent[x] = parent[parent[x]] x = parent[x] end return x end
	local function join(a, b) local ra, rb = find(a), find(b) if ra ~= rb then parent[ra] = rb end end
	local isGround = {}
	for i, p in parts do if GROUND[p.Name] then isGround[i] = true end end
	local CELL, grid, big = 6, {}, {}
	for i = 1, N do
		local a = info[i]
		if isGround[i] then
			-- ground does not join things to each other
		elseif a.e.X > 12 or a.e.Z > 12 or a.e.Y > 20 then
			table.insert(big, i)
		else
			local lo, hi = a.c - a.e, a.c + a.e
			for x = math.floor(lo.X/CELL), math.floor(hi.X/CELL) do
				for y = math.floor(lo.Y/CELL), math.floor(hi.Y/CELL) do
					for z = math.floor(lo.Z/CELL), math.floor(hi.Z/CELL) do
						local k = x .. "," .. y .. "," .. z
						local cell = grid[k]
						if not cell then grid[k] = {i} else
							for _, j in cell do if find(i) ~= find(j) and touch(a, info[j]) then join(i, j) end end
							table.insert(cell, i)
						end
					end
				end
			end
		end
		if i % 2000 == 0 then task.wait() end
	end
	for n, i in big do
		for j = 1, N do if j ~= i and not isGround[j] and find(i) ~= find(j) and touch(info[i], info[j]) then join(i, j) end end
		if n % 20 == 0 then task.wait() end
	end
	-- a group is grounded if any part of it meets a ground part
	local grounded = {}
	local grounds = {}
	for i = 1, N do if isGround[i] then table.insert(grounds, i) end end
	for i = 1, N do
		if not isGround[i] and not grounded[find(i)] then
			for _, g in grounds do
				local pg = parts[g]
				local hit
				if pg.Name == "Hill" then
					hit = (info[i].c - info[g].c).Magnitude - info[i].e.Y <= info[g].h.X
				else
					hit = touch(info[i], info[g])
				end
				if hit then grounded[find(i)] = true break end
			end
		end
		if i % 1500 == 0 then task.wait() end
	end
	local groups = {}
	for i = 1, N do
		local r = find(i)
		local p = parts[i]
		if not isGround[i] and not grounded[r] and not MEANT_TO_FLOAT[p.Name] then
			groups[r] = groups[r] or {n = 0, first = p, minY = math.huge}
			groups[r].n += 1
			groups[r].minY = math.min(groups[r].minY, info[i].c.Y - info[i].e.Y)
		end
	end
	local summary, order = {}, {}
	for _, g in groups do
		local p = g.first
		local model = p.Parent
		local key = (model.Parent and model.Parent.Name or "?") .. "/" .. model.Name .. " :: " .. p.Name
		if not summary[key] then
			summary[key] = {groups = 0, parts = 0, at = p.Position, minY = g.minY}
			table.insert(order, key)
		end
		summary[key].groups += 1
		summary[key].parts += g.n
	end
	table.sort(order, function(a, b) return summary[a].groups > summary[b].groups end)
	local lines = {string.format("%d visible parts, %d kinds not touching anything", N, #order)}
	for i, key in order do
		if i > (limit or 60) then break end
		local v = summary[key]
		table.insert(lines, string.format("%s | groups %d parts %d | e.g. %.1f,%.1f,%.1f y>=%.2f", key, v.groups, v.parts, v.at.X, v.at.Y, v.at.Z, v.minY))
	end
	return table.concat(lines, "\n")
end
