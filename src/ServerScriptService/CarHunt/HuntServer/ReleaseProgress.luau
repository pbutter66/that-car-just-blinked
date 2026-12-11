local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Analytics = game:GetService("AnalyticsService")
local Badges = game:GetService("BadgeService")
local config = script.Parent.ReleaseSettings
local Progress = {}
local steps = {"Joined", "First valid reveal", "First catch", "First garage view", "First horn purchase"}

-- Queue only observed actions. A purchase can happen before the first garage visit.
-- Emitting the sequence in order avoids filling in a visit that never happened.
local function flush(p)
    local f = p.funnel
    if not f or f.nextStep > #steps or f.sending then return end
    f.sending = true
    task.defer(function()
        while f.nextStep <= #steps and f.seen[f.nextStep] and not p.gone do
            local step = f.nextStep
            if not RunService:IsStudio() and game.GameId > 0 then
                local ok
                for attempt = 1, 3 do
                    if p.player.Parent ~= Players then break end
                    ok = pcall(function()
                        Analytics:LogOnboardingFunnelStepEvent(p.player, step, steps[step])
                    end)
                    if ok then break end
                    if attempt < 3 then task.wait(attempt) end
                end
                if not ok then break end
            end
            f.nextStep = step + 1
        end
        f.sending = false
    end)
end

function Progress.observe(p, step)
    local f = p.funnel
    if not f then return end
    if not f.seen[step] then
        f.seen[step] = workspace:GetServerTimeNow() - f.start
        if RunService:IsStudio() then
            if workspace:GetAttribute("ShowMetrics") then print(string.format("[Car Hunt beta] Bay %02d | %s | %.1fs", p.number, steps[step], f.seen[step])) end
        end
    end
    flush(p)
end

function Progress.begin(p)
    if not p.ready or not p.bay or p.visited then return end
    p.visited = true
    if config.EnableFunnel.Value then
        p.funnel = {seen = {}, nextStep = 1, start = p.started or workspace:GetServerTimeNow()}
        Progress.observe(p, 1)
    end
end

function Progress.badge(p, name)
    local id = config.BadgeIds[name].Value
    if not config.EnableBadges.Value or id <= 0 or RunService:IsStudio() or game.GameId <= 0 then return end
    p.badgeJobs = p.badgeJobs or {}
    if p.badgeJobs[id] then return end
    p.badgeJobs[id] = true
    task.defer(function()
        for attempt = 1, 3 do
            if p.gone or p.player.Parent ~= Players then break end
            local ok, granted = pcall(function()
                if Badges:UserHasBadgeAsync(p.player.UserId, id) then return true end
                return Badges:AwardBadgeAsync(p.player.UserId, id)
            end)
            if ok and granted then return end
            if attempt < 3 then task.wait(2 * attempt) end
        end
        p.badgeJobs[id] = nil
        if not p.gone then warn("[Car Hunt] Badge pending on next eligible event or join", name) end
    end)
end

function Progress.restoreBadges(p)
    if p.revealed then Progress.badge(p, "FirstHonk") end
    if #p.order > 0 then Progress.badge(p, "FirstCatch") end
    if p.owned.Busipede then Progress.badge(p, "BusSpotter") end
end

local function challengeEvent(p, eventName)
    if RunService:IsStudio() then
        if workspace:GetAttribute("ShowMetrics") then print(string.format("[Car Hunt beta] Bay %02d | %s", p.number, eventName)) end
    elseif game.GameId > 0 then
        task.defer(function()
            if p.player.Parent == Players then
                pcall(function() Analytics:LogCustomEvent(p.player, eventName, 1) end)
            end
        end)
    end
end

-- Keep the longest suffix of consecutive different species. A,B,A leaves B,A.
function Progress.clue(p, species)
    if not config.EnableClueStreak.Value or p.spotted then return false end
    if not species then
        if #p.streak > 0 then p.retryClue = true end
        p.streak = {}
        return false
    end
    if #p.streak == 0 then
        challengeEvent(p, "ClueStreakStart")
        if p.retryClue then
            challengeEvent(p, "ClueStreakRetry")
            p.retryClue = false
        end
    end
    local previous = table.find(p.streak, species)
    if previous then
        for _ = 1, previous do table.remove(p.streak, 1) end
    end
    table.insert(p.streak, species)
    if #p.streak < 3 then return false end
    p.streak = {}
    p.spotted = true
    challengeEvent(p, "ClueStreakComplete")
    return true
end

function Progress.sign(p)
    if not p.bay then return end
    local enabled = config.EnableClueStreak.Value
    p.bay.GarageSign.Lettering.DotTrim.Visible = enabled and p.spotted or false
    p.player:SetAttribute("HuntChallenge", enabled)
    p.player:SetAttribute("HuntSpotted", enabled and p.spotted or false)
    p.player:SetAttribute("HuntStreak", p.spotted and 3 or #p.streak)
end
return Progress
