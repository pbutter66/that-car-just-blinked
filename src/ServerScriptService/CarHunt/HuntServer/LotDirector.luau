-- Phase 1 anomaly director. Every public car is a real creature, but most are dormant: they
-- hold still and a honk at one is a wrong guess. The director keeps a small budget of living
-- cars awake in each row (half the players, rounded up, from 1 to maxPerRow), moves the life
-- to another stall every couple of minutes, and schedules harmless movements with a visible
-- cause (gust, runaway cart, bird) so that "it moved" alone never proves a car is alive.
local Director = {}

local function between(range)
    return range[1] + math.random() * (range[2] - range[1])
end

function Director.new(args)
    local self = {}
    local cars, remote, config, metric = args.cars, args.remote, args.config, args.metric
    local D, A = config.Director, config.Ambient
    local timers = {{}, {}, {}}
    local nextAmbient = 0
    local letters = {"A", "B", "C"}

    local function budget()
        return math.clamp(math.ceil(args.players() / 2), D.minPerRow or 1, D.maxPerRow)
    end
    local function weight(car)
        local spec = config.Species[car.species]
        return spec and spec.wakeWeight or 1
    end
    local function pick(list)
        local total = 0
        for _, car in ipairs(list) do total = total + weight(car) end
        local r = math.random() * total
        for _, car in ipairs(list) do
            r = r - weight(car)
            if r <= 0 then return car end
        end
        return list[#list]
    end
    local function wake(car, t)
        car.dormant, car.held = false, nil
        car.wokeAt, car.sleepAt = t, t + between(D.liveFor)
        car.model:SetAttribute("Dormant", false)
        metric("wake %s %s (row %s, budget %d)", car.model.Name, car.species, letters[car.tier] or "?", budget())
    end
    local function sleep(car, t)
        car.dormant, car.wokeAt, car.sleepAt, car.sleptAt = true, nil, nil, t
        car.model:SetAttribute("Dormant", true)
        metric("sleep %s %s (its life moves to another stall)", car.model.Name, car.species)
    end
    self.budget = budget
    self.wake, self.sleep = wake, sleep
    -- Someone close enough to be walking up to this car (horn reach plus a little).
    local function watched(car)
        local at = car.model.Body.Position
        for _, pos in ipairs(args.roots()) do
            if (pos - at).Magnitude <= D.holdRange then return true end
        end
        return false
    end

    local function ambient(t)
        local roots = args.roots()
        if #roots == 0 then return end
        -- Favour rows someone is near, so the scenes are seen.
        local rowZ = {}
        for _, car in pairs(cars) do
            if not car.owner and car.tier then rowZ[car.tier] = car.home.Position.Z end
        end
        local weights, total = {}, 0
        for row = 1, 3 do
            local w = 0
            if rowZ[row] then
                w = 1
                for _, pos in ipairs(roots) do
                    if math.abs(pos.Z - rowZ[row]) < A.nearRow then w = 4 end
                end
            end
            weights[row], total = w, total + w
        end
        if total <= 0 then return end
        local r, row = math.random() * total, 1
        for i = 1, 3 do
            r = r - weights[i]
            if r <= 0 then row = i; break end
        end
        local kindTotal = 0
        for _, w in pairs(A.kinds) do kindTotal = kindTotal + w end
        local k, kind = math.random() * kindTotal, "bird"
        for name, w in pairs(A.kinds) do
            k = k - w
            if k <= 0 then kind = name; break end
        end
        if kind == "gust" then
            for _, car in pairs(cars) do
                if car.tier == row and not car.owner then car.bumpedAt, car.bumpedBy = t, "gust" end
            end
            remote:FireAllClients("ambient", "gust", letters[row], math.random() < 0.5 and 1 or -1, t + 0.2)
            metric("ambient gust along row %s", letters[row])
            return
        end
        local pool, sleepers = {}, {}
        for _, car in pairs(cars) do
            -- A car whose life just left it is not bumped at once: that would look like the same
            -- car still moving.
            if car.tier == row and not car.owner and car.phase == "parked"
                and not (car.sleptAt and t - car.sleptAt < A.restAfterSleep) then
                table.insert(pool, car)
                if car.dormant then table.insert(sleepers, car) end
            end
        end
        local list = (#sleepers > 0 and math.random() < A.dormantBias) and sleepers or pool
        if #list == 0 then return end
        local car = list[math.random(#list)]
        -- Row C's south side is the mall front, so carts come from the aisle side.
        local side = row == 3 and 1 or (math.random() < 0.5 and 1 or -1)
        car.bumpedAt, car.bumpedBy = t, kind
        remote:FireAllClients("ambient", kind, car.model, side, t + 0.2)
        metric("ambient %s at %s (%s)", kind, car.model.Name, car.dormant and "dormant" or "awake")
    end

    function self.step(t)
        local want = budget()
        for row = 1, 3 do
            local awake, sleepers = 0, {}
            for _, car in pairs(cars) do
                if car.tier == row and not car.owner and car.species then
                    if not car.dormant then
                        local due = car.phase == "parked" and car.sleepAt and t >= car.sleepAt
                        if due and t < car.sleepAt + D.maxHold and watched(car) then
                            due = false
                            if not car.held then
                                car.held = true
                                metric("hold %s %s awake: a player is near it", car.model.Name, car.species)
                            end
                        end
                        if due then
                            sleep(car, t)
                            table.insert(timers[row], t + between(D.relocate))
                        else
                            awake = awake + 1
                        end
                    elseif car.phase == "parked" and not (car.sleptAt and t - car.sleptAt < 20)
                        and not (car.alarmUntil and t < car.alarmUntil + 8) then
                        table.insert(sleepers, car)
                    end
                end
            end
            local list = timers[row]
            table.sort(list)
            local need = want - awake
            while need > 0 and list[1] and list[1] <= t and #sleepers > 0 do
                table.remove(list, 1)
                local car = pick(sleepers)
                table.remove(sleepers, table.find(sleepers, car))
                wake(car, t)
                need = need - 1
            end
            while #list < need do table.insert(list, t + between(D.wakeDelay)) end
            table.sort(list)
            while #list > math.max(need, 0) do table.remove(list) end
        end
        if t >= nextAmbient then
            nextAmbient = t + between(A.every)
            ambient(t)
        end
    end
    return self
end

return Director