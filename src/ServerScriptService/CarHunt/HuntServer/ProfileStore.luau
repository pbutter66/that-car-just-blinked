local Http = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local DataStores = game:GetService("DataStoreService")
local Book = require(game:GetService("ReplicatedStorage").CarHunt.Shared.FieldGuide)
local Store = {}
local LEASE = 160
local function blank()
    return {version = 2, coins = 0, tier = 1, trained = false, owned = {}, order = {},
        visited = false, revealed = false, spotted = false, streak = {}, upgrades = {}}
end
local function uint(v)
    return type(v) == "number" and v >= 0 and v < 2^53 and v == math.floor(v)
end
local function valid(v)
    if type(v) ~= "table" or (v.version ~= 1 and v.version ~= 2) or not uint(v.coins) or not uint(v.tier)
        or not Book.Horns[v.tier] or type(v.trained) ~= "boolean" or type(v.owned) ~= "table"
        or type(v.order) ~= "table" then return false end
    if v.owner ~= nil and (type(v.owner) ~= "string" or not uint(v.expires)) then return false end
    -- Upgrade levels (added Dec 2026, optional so older saves still load): {Luck = 3, ...}
    if v.upgrades ~= nil then
        if type(v.upgrades) ~= "table" then return false end
        for key, level in pairs(v.upgrades) do
            local u = Book.UpgradeByKey[key]
            if not u or not uint(level) or level > u.max then return false end
        end
    end
    local seen, n = {}, 0
    for i, name in ipairs(v.order) do
        if not Book.ByName[name] or seen[name] or not uint(v.owned[name]) or v.owned[name] == 0 then return false end
        seen[name], n = true, i
    end
    for i in pairs(v.order) do if not uint(i) or i < 1 or i > n then return false end end
    for name in pairs(v.owned) do if not seen[name] then return false end end
    if v.version == 2 then
        if type(v.visited) ~= "boolean" or type(v.revealed) ~= "boolean" or type(v.spotted) ~= "boolean"
            or type(v.streak) ~= "table" then return false end
        local distinct, count = {}, 0
        for i, name in ipairs(v.streak) do
            if i > 2 or not Book.ByName[name] or distinct[name] then return false end
            distinct[name], count = true, i
        end
        for i in pairs(v.streak) do if not uint(i) or i < 1 or i > count then return false end end
        if v.spotted and count > 0 then return false end
    end
    return true
end

function Store.snapshot(p)
    local v = blank()
    v.coins, v.tier, v.trained = p.coins, p.tier, p.trained
    v.visited, v.revealed, v.spotted = p.visited == true, p.revealed == true, p.spotted == true
    for i, name in ipairs(p.streak or {}) do v.streak[i] = name end
    for i, name in ipairs(p.order) do v.order[i], v.owned[name] = name, p.owned[name] end
    for key, level in pairs(p.upgrades or {}) do
        if Book.UpgradeByKey[key] and level > 0 then v.upgrades[key] = level end
    end
    return v
end

local function update(session, transform)
    local status
    for attempt = 1, 4 do
        status = nil
        local ok, result = pcall(function()
            local ds = DataStores:GetDataStore(session.store)
            return ds:UpdateAsync(session.key, function(old)
                local nextValue
                nextValue, status = transform(old)
                return nextValue
            end)
        end)
        if ok and result and status == "ok" then return true, result end
        if ok and (status == "invalid" or status == "lost" or status == "done") then return status == "done", status end
        if attempt < 4 then task.wait(2^(attempt - 1)) end
    end
    return false, status == "locked" and "locked" or "unavailable"
end

function Store.open(id)
    -- Studio only: tick the Workspace attribute StudioNewPlayer to play as a brand-new player.
    -- Nothing is read or saved, so the Studio test save is left as it was.
    if RunService:IsStudio() and (game.GameId == 0 or game.PlaceId == 0 or id <= 0
        or workspace:GetAttribute("StudioNewPlayer")) then
        return {localOnly = true}, blank()
    end
    local s = {token = Http:GenerateGUID(false), key = "player_" .. id,
        store = RunService:IsStudio() and "CarBlinked_Studio_v1" or "CarBlinked_Players_v1"}
    local ok, data = update(s, function(old)
        if old ~= nil and not valid(old) then return nil, "invalid" end
        local v = old or blank()
        if v.owner and v.owner ~= s.token and v.expires > os.time() then return nil, "locked" end
        if v.version == 1 then
            v.visited = v.trained or #v.order > 0 or v.tier > 1
            v.revealed = v.trained or #v.order > 0
            v.version, v.spotted, v.streak = 2, false, {}
        end
        v.upgrades = v.upgrades or {}
        v.owner, v.expires = s.token, os.time() + LEASE
        return v, "ok"
    end)
    if ok then return s, data end
    -- Studio only: a place without API access still opens a local test profile (never saved).
    if RunService:IsStudio() and data == "unavailable" then
        warn("[Car Hunt] DataStore unavailable in Studio; using a local-only test profile.")
        return {localOnly = true}, blank()
    end
    return nil, data
end

function Store.write(s, snapshot, release)
    if s.localOnly then return true end
    local stamp = Http:GenerateGUID(false)
    return update(s, function(old)
        if not valid(old) then return nil, "invalid" end
        if release and old.stamp == stamp and old.owner == nil then return nil, "done" end
        if old.owner ~= s.token then return nil, "lost" end
        local v = Store.snapshot(snapshot)
        v.stamp = stamp
        if not release then v.owner, v.expires = s.token, os.time() + LEASE end
        return v, "ok"
    end)
end
return Store
