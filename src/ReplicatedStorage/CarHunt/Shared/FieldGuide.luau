local Book = {}
Book.Horns = {
    {name = "Pocket Horn", price = 0, reach = 22, row = "A"},
    {name = "Double Horn", price = 150, reach = 34, row = "B"},
    {name = "Depot Horn", price = 2500, reach = 48, row = "C"},
}
-- coins: paid for each catch of that species (times the ID streak multiplier).
-- rate: garage income per second while it is one of your best three (see Book.Copies).
-- Economy pass (Dec 2026): Row B/C rates were 10/14/35/50 and the Depot Horn 1,500. With those,
-- a typical player owned everything and maxed every upgrade in about 14 minutes, and the garage
-- paid ten times what catching did. Early numbers (Row A, Double Horn) are unchanged.
Book.Species = {
    {name = "Wagback", row = "A", rate = 3, coins = 25, clue = "A wiper wags like a tail."},
    {name = "Sneaker Sedan", row = "A", rate = 4, coins = 35, clue = "One tire taps the pavement."},
    {name = "Yawn Van", row = "B", rate = 8, coins = 100, clue = "A cargo shutter yawns."},
    {name = "Cone Crab", row = "B", rate = 10, coins = 140, clue = "Two roof cones pinch together."},
    {name = "Stretch Limo", row = "C", rate = 18, coins = 350, clue = "The middle stretches."},
    {name = "Busipede", row = "C", rate = 25, coins = 500, clue = "The stop sign folds inward."},
}
-- Every catch of a species after the first raises that species' stand by `step` of its rate,
-- up to `max` extra catches (+200% at 21 caught). Catching keeps growing the garage, so it stays
-- worth doing after the Book is full. Set step = 0 to turn it off.
Book.Copies = {step = 0.1, max = 20}
Book.ByName = {}
for i, s in ipairs(Book.Species) do
    s.index = i
    Book.ByName[s.name] = s
end

-- Coin upgrades sold in the shop below the horns. Each level costs `base * growth^level` coins
-- (rounded to 5) and adds `step` to its bonus. Levels are saved with the profile. Edit freely:
--   Luck   - catch coins +12% a level (25 levels, +300%; 100 coins up to about 450K)
--   Polish - garage income +10% a level (25 levels, +250%; 150 coins up to about 1.1M)
--   Shoes  - run speed +0.4 studs/s a level (5 levels, 16 -> 18; living cars run 12.5-22)
-- Simulated (Dec 2026): a typical player maxes Luck in about 2.3 h and Polish in about 3.6 h,
-- buying something every few minutes early on and about every 10 minutes in the second hour.
Book.Upgrades = {
    {key = "Luck", name = "Lucky Horn", max = 25, base = 100, growth = 1.42, step = 0.12,
        about = "catch coins", percent = true, color = Color3.fromRGB(255, 126, 48)},
    {key = "Polish", name = "Garage Polish", max = 25, base = 150, growth = 1.45, step = 0.1,
        about = "garage income", percent = true, color = Color3.fromRGB(70, 240, 255)},
    {key = "Shoes", name = "Turbo Sneakers", max = 5, base = 300, growth = 2.3, step = 0.4,
        about = "run speed", percent = false, color = Color3.fromRGB(255, 92, 210)},
}
Book.UpgradeByKey = {}
for i, u in ipairs(Book.Upgrades) do
    u.index = i
    Book.UpgradeByKey[u.key] = u
end
-- Price of the next level after `level` (nil when maxed).
function Book.upgradeCost(u, level)
    if level >= u.max then return nil end
    return math.max(5, math.floor(u.base * u.growth ^ level / 5 + 0.5) * 5)
end
-- Total bonus at `level`: a fraction (0.45 = +45%) for percent upgrades, studs/s for Shoes.
function Book.upgradeBonus(u, level)
    return u.step * math.clamp(level or 0, 0, u.max)
end
-- "+45%" / "+1.2"
function Book.upgradeShort(u, level)
    local b = Book.upgradeBonus(u, level)
    if u.percent then return string.format("+%d%%", math.floor(b * 100 + 0.5)) end
    return "+" .. (string.format("%.1f", b):gsub("%.0$", ""))
end
-- "+45% catch coins" / "+1.2 run speed"
function Book.upgradeText(u, level)
    return Book.upgradeShort(u, level) .. " " .. u.about
end

-- One species' stand income per second when `count` of it have been caught.
function Book.standRate(name, count)
    local s = Book.ByName[name]
    if not s then return 0 end
    return s.rate * (1 + Book.Copies.step * math.clamp((count or 1) - 1, 0, Book.Copies.max))
end
-- "3" / "3.6" for rates that may carry a tenth.
function Book.rateText(n)
    if n == math.floor(n) then return tostring(n) end
    return (string.format("%.1f", n):gsub("%.0$", ""))
end

-- The best three species and what they earn together. `owned` (species -> count) adds the
-- repeat-catch bonus, and the ranking follows it, so the three that earn most are on the stands.
-- Without `owned` the base rates are used.
function Book.stands(order, owned)
    local ranked, first = {}, {}
    for i, name in ipairs(order) do
        ranked[i], first[name] = name, i
    end
    local function earns(name)
        return owned and Book.standRate(name, owned[name]) or Book.ByName[name].rate
    end
    table.sort(ranked, function(a, b)
        local x, y = earns(a), earns(b)
        if x == y then return first[a] < first[b] end
        return x > y
    end)
    local top, rate = {}, 0
    for i = 1, math.min(3, #ranked) do
        top[i] = ranked[i]
        rate = rate + earns(ranked[i])
    end
    return top, rate
end
-- The same articulated parts are used by the live clues and the garage miniatures.
function Book.cluePose(species, name, rest, hinge, length, amount)
    if species=="Stretch Limo" then
        -- The nose and tail ride out rigidly (2.5 in all); only the middle third spreads,
        -- so a limo built in three groups reads as its middle stretching.
        local core=length/6
        return CFrame.new(0,0,1.25*math.clamp(rest.Position.Z/core,-1,1)*amount)*rest
    elseif name=="ConeLeft" or name=="ConeRight" then
        local side=name=="ConeLeft" and -1 or 1
        local base=CFrame.new(side*2.05,4.55,-1)
        return base*CFrame.Angles(0,0,side*.50*amount)*base:Inverse()*rest
    elseif hinge and (name=="Shutter" or name=="ShutterSlat" or name=="StopSign" or name=="StopBar") then
        local turn=species=="Yawn Van" and CFrame.Angles(0,0,-1.1*amount) or CFrame.Angles(0,-1.32*amount,0)
        return hinge*turn*hinge:Inverse()*rest
    end
end
return Book
