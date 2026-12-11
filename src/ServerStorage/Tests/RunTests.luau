-- Automated tests for the game rules. Run in Studio's command bar (edit mode):
--   print(require(game.ServerStorage.Tests.RunTests:Clone())())
-- Tests clones of the real modules, so nothing in the place changes and nothing is saved.
return function()
    local Shared = game:GetService("ReplicatedStorage").CarHunt.Shared
    local Server = game:GetService("ServerScriptService").CarHunt.HuntServer
    local function load(m) return require(m:Clone()) end
    local Book = load(Shared.FieldGuide)
    local Config = load(Shared.BlinkConfig)
    local Reel = load(Shared.TowReel)
    local Rules = load(Server.HuntRules)
    local Store = load(Server.ProfileStore)

    local passed, failed, lines = 0, 0, {}
    local function test(group, name, fn)
        local ok, err = pcall(fn)
        if ok then passed += 1 else failed += 1 end
        table.insert(lines, string.format("%s | %s | %s%s", ok and "PASS" or "FAIL", group, name, ok and "" or (" -> " .. tostring(err))))
    end
    local function eq(a, b, what)
        if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
    end
    local function profile(extra)
        local p = {tier = 1, coins = 0, trained = true, owned = {}, order = {}, upgrades = {}}
        for k, v in pairs(extra or {}) do p[k] = v end
        return p
    end
    local function car(extra)
        local c = {tier = 1, phase = "parked", species = "Wagback", dormant = false}
        for k, v in pairs(extra or {}) do c[k] = v end
        return c
    end

    test("Honk", "no car selected is refused", function() eq(Rules.honk(profile(), nil, 0), "aim") end)
    test("Honk", "car out of horn reach is refused", function() eq(Rules.honk(profile(), car(), 23), "range") end)
    test("Honk", "car just inside reach is revealed", function() eq(Rules.honk(profile(), car(), 22), "reveal") end)
    test("Honk", "another player's practice car is private", function() eq(Rules.honk(profile(), car({owner = {}}), 5), "private") end)
    test("Honk", "second chase at once is refused", function() eq(Rules.honk(profile({chase = {}}), car(), 5), "already") end)
    test("Honk", "a car already running is busy", function() eq(Rules.honk(profile(), car({phase = "chase"}), 5), "busy") end)
    test("Honk", "weak horn cannot wake a higher row", function() eq(Rules.honk(profile(), car({tier = 2}), 5), "tier") end)
    test("Honk", "untrained player is sent to practice", function() eq(Rules.honk(profile({trained = false}), car(), 5), "practice") end)
    test("Honk", "ordinary car is a wrong guess", function() eq(Rules.honk(profile(), car({dormant = true}), 5), "decoy") end)

    local function chasing(p)
        local c = car()
        Rules.claim(p, c, 0, Vector3.zero)
        c.phase, c.pursued = "chase", true
        return c
    end
    test("Catch", "a valid catch pays the species reward", function()
        local p = profile()
        local ok, reward = Rules.award(p, chasing(p))
        eq(ok, true) eq(reward, 25, "reward") eq(p.coins, 25, "coins") eq(p.owned.Wagback, 1, "owned") eq(p.rate, 3, "income")
    end)
    test("Catch", "the same catch cannot pay twice", function()
        local p = profile()
        local c = chasing(p)
        Rules.award(p, c)
        eq(Rules.award(p, c), false) eq(p.coins, 25, "coins")
    end)
    test("Catch", "no award without chasing the car", function()
        local p = profile()
        local c = chasing(p)
        c.pursued = false
        eq(Rules.award(p, c), false)
    end)
    test("Catch", "another player cannot take the catch", function()
        local p = profile()
        eq(Rules.award(profile(), chasing(p)), false)
    end)
    test("Catch", "a streak of correct guesses raises the reward", function()
        local p = profile({idStreak = 2})
        local _, reward = Rules.award(p, chasing(p))
        eq(reward, math.floor(25 * Config.multiplier(2) + 0.5), "reward")
    end)
    test("Catch", "streak multiplier is capped", function()
        eq(Config.multiplier(9999), Config.multiplier(Config.Honk.streakCap)) eq(Config.multiplier(-5), 1)
    end)

    test("Economy", "horn prices rise and reach grows", function()
        for i = 2, #Book.Horns do
            assert(Book.Horns[i].price > Book.Horns[i - 1].price, "price")
            assert(Book.Horns[i].reach > Book.Horns[i - 1].reach, "reach")
        end
    end)
    test("Economy", "upgrade costs rise every level and stop at max", function()
        for _, u in ipairs(Book.Upgrades) do
            local last = 0
            for level = 0, u.max - 1 do
                local cost = Book.upgradeCost(u, level)
                assert(cost > last, u.key .. " level " .. level)
                last = cost
            end
            eq(Book.upgradeCost(u, u.max), nil, u.key .. " at max")
        end
    end)
    test("Economy", "upgrade bonus is clamped to the level range", function()
        local u = Book.UpgradeByKey.Luck
        eq(Book.upgradeBonus(u, -3), 0) eq(Book.upgradeBonus(u, 999), u.step * u.max)
    end)
    test("Economy", "repeat catches grow a stand up to the cap", function()
        eq(Book.standRate("Wagback", 1), 3) eq(Book.standRate("Wagback", 1000), 3 * (1 + Book.Copies.step * Book.Copies.max))
        eq(Book.standRate("Not A Car", 1), 0)
    end)
    test("Economy", "garage shows only the best three", function()
        local top, rate = Book.stands({"Wagback", "Busipede", "Yawn Van", "Stretch Limo"})
        eq(#top, 3) eq(top[1], "Busipede") eq(rate, 25 + 18 + 8)
    end)
    test("Economy", "Garage Polish raises income", function()
        local p = profile({owned = {Busipede = 1}, order = {"Busipede"}, upgrades = {Polish = 10}})
        local _, rate = Rules.income(p)
        eq(rate, 50)
    end)

    local function run(profileName, holder)
        local cfg = Config.Reel.profiles[profileName]
        local s = Reel.new(Config.Reel, cfg, Reel.surges(cfg, Random.new(7), Config.Reel.maxTime))
        for _ = 1, 2000 do
            local result = Reel.step(s, 1 / 60, holder(s), 0)
            if result then return result end
        end
        return "none"
    end
    test("Tow reel", "letting go when it revs lands every car", function()
        for name in pairs(Config.Reel.profiles) do
            eq(run(name, function(s) return Reel.phase(s, s.time + 0.05) == 0 end), "landed", name)
        end
    end)
    test("Tow reel", "never holding slips the cable", function()
        eq(run("Wagback", function() return false end), "slipped")
    end)
    test("Tow reel", "holding through every surge snaps public cars", function()
        for _, name in ipairs({"Wagback", "Sneaker Sedan", "Yawn Van", "Cone Crab", "Stretch Limo", "Busipede"}) do
            eq(run(name, function() return true end), "snapped", name)
        end
    end)
    test("Tow reel", "the practice cable cannot snap", function()
        eq(run("Practice", function() return true end), "landed")
    end)
    test("Tow reel", "only long cars get extra reach", function()
        eq(Reel.trim(13.4), 0) assert(Reel.trim(21) > 3)
    end)

    test("Movement", "route sampling is clamped to its ends", function()
        local route = Rules.route(false, 1, false)
        local x0, z0 = Rules.sample(route, -1)
        local x1, z1 = Rules.sample(route, 5)
        assert(math.abs(x0) < 1e-6 and math.abs(z0) < 1e-6 and math.abs(x1 - 38) < 1e-6 and math.abs(z1 - 17) < 1e-6, "ends")
    end)
    test("Movement", "touch counts beside the car, not far away or overhead", function()
        eq(Rules.contact(0, 0, 0, 8, 14), true) eq(Rules.contact(20, 0, 0, 8, 14), false) eq(Rules.contact(0, 40, 0, 8, 14), false)
    end)

    test("Saving", "snapshot keeps progress", function()
        local v = Store.snapshot({coins = 99, tier = 2, trained = true, order = {"Wagback"}, owned = {Wagback = 2}, upgrades = {Luck = 3}})
        eq(v.coins, 99) eq(v.tier, 2) eq(v.owned.Wagback, 2) eq(v.upgrades.Luck, 3)
    end)
    test("Saving", "snapshot drops unknown or empty upgrades", function()
        local v = Store.snapshot({coins = 0, tier = 1, trained = false, order = {}, owned = {}, upgrades = {Hack = 5, Luck = 0}})
        eq(v.upgrades.Hack, nil) eq(v.upgrades.Luck, nil)
    end)

    table.insert(lines, string.format("TOTAL: %d passed, %d failed", passed, failed))
    return table.concat(lines, "\n")
end
