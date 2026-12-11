local Shared = game:GetService("ReplicatedStorage").CarHunt.Shared
local Book = require(Shared.FieldGuide)
local Config = require(Shared.BlinkConfig)
local Rules = {
    Cooldown = 1,
    Reveal = 0.55,
    Chase = 8,
    Refill = 4,
    CatchCoins = 25, -- the practice car (public cars pay their species' coins from the FieldGuide)
}

function Rules.honk(profile, car, distance)
    if not car then return "aim" end
    if distance > Book.Horns[profile.tier].reach then return "range" end
    if car.owner and car.owner ~= profile then return "private" end
    if profile.chase then return "already" end
    if car.phase ~= "parked" then return "busy" end
    if profile.tier < car.tier then return "tier" end
    -- Players still on the tutorial are sent back to their practice car before any guess counts.
    if not car.owner and not profile.trained then return "practice" end
    -- Every public car is a creature now; a dormant one is a wrong guess.
    if car.species == nil or car.dormant then return "decoy" end
    return "reveal"
end

function Rules.claim(profile, car, now, origin)
    profile.chase = car
    car.finder = profile
    car.honkOrigin = origin
    car.pursued = false
    car.phase = "reveal"
    car.start = now
end

function Rules.release(car)
    if car.finder then car.finder.chase = nil end
    car.finder, car.honkOrigin, car.pursued = nil, nil, false
end

-- Upgrade level and bonus for a profile (see Book.Upgrades).
function Rules.level(profile, key)
    return profile.upgrades and profile.upgrades[key] or 0
end
function Rules.bonus(profile, key)
    return Book.upgradeBonus(Book.UpgradeByKey[key], Rules.level(profile, key))
end
-- Garage income per second: the best three species (with their repeat-catch bonus), times
-- Garage Polish.
function Rules.income(profile)
    local stands, base = Book.stands(profile.order, profile.owned)
    return stands, math.floor(base * (1 + Rules.bonus(profile, "Polish")) + 0.5)
end

function Rules.award(profile, car)
    if car.phase ~= "chase" or car.finder ~= profile or profile.chase ~= car or not car.honkOrigin or not car.pursued then return false end
    car.phase = "caught"
    Rules.release(car)
    local species = car.species
    local count = (profile.owned[species] or 0) + 1
    profile.owned[species] = count
    -- Public catches pay more for every correct identification in a row (reset by a wrong honk).
    local reward = Rules.CatchCoins
    if not car.owner then
        local base = Book.ByName[species] and Book.ByName[species].coins or Rules.CatchCoins
        reward = math.floor(base * Config.multiplier(profile.idStreak or 0) * (1 + Rules.bonus(profile, "Luck")) + 0.5)
        profile.idStreak = (profile.idStreak or 0) + 1
    end
    profile.coins = profile.coins + reward
    if count == 1 then table.insert(profile.order, species) end
    -- Every catch can raise the garage (a new species, or another of one on a stand).
    profile.stands, profile.rate = Rules.income(profile)
    if car.owner == profile then profile.trained = true end
    return true, reward
end

-- Route offsets are in lot space. Each path starts in a clear aisle.
-- The signs mirror routes near the two curbs.
function Rules.route(private, sign, towardStorefront, long)
    if private then
        return {{0, 0}, {0, -12}, {18 * sign, -16}, {36 * sign, -13}}
    end
    if long then
        -- A bus or limo pulls straight out to the middle of the B-C aisle, then runs along it.
        -- With its axles kept on this line it clears every stall around it by about a stud.
        return {{0, 0}, {0, 18.25}, {36 * sign, 18.25}}
    end
    if towardStorefront then
        return {{0, 0}, {0, -15}, {18 * sign, -18}, {38 * sign, -17}}
    end
    return {{0, 0}, {0, 15}, {18 * sign, 18}, {38 * sign, 17}}
end

-- `ahead` reads the point that many studs further along (negative: behind). The first and
-- last legs carry on in straight lines past the ends of the route.
function Rules.sample(points, fraction, ahead)
    local total, lengths = 0, {}
    for i = 1, #points - 1 do
        local a, b = points[i], points[i + 1]
        lengths[i] = math.sqrt((b[1] - a[1])^2 + (b[2] - a[2])^2)
        total = total + lengths[i]
    end
    local left = math.max(0, math.min(1, fraction)) * total + (ahead or 0)
    for i, length in ipairs(lengths) do
        if left <= length or i == #lengths then
            local a, b = points[i], points[i + 1]
            local dx, dz = b[1] - a[1], b[2] - a[2]
            return a[1] + dx * left / length, a[2] + dz * left / length, dx / length, dz / length
        end
        left = left - length
    end
end

-- Root position in the car body's local frame. Includes avatar width and legs. `extra` widens the
-- reach for a player on a slow connection (Config.Lag).
function Rules.contact(x, y, z, width, length, extra)
    local dx = math.max(0, math.abs(x) - width / 2)
    local dz = math.max(0, math.abs(z) - length / 2)
    return y >= -4.5 and y <= 5 and dx * dx + dz * dz <= (1.65 + (extra or 0))^2
end

return Rules
