-- Tow hook and reel: the tug-of-war after a car is hooked. Shared by the server, which decides
-- the outcome, and the hooking player's client, which draws the gauge without waiting for the
-- network. Tuning lives in BlinkConfig (Config.Reel).
local Reel = {}

-- Studs to take off a long car's distance from you (and add to where it lands): the hook reaches,
-- and reels in, a car by its nearer end. Row A cars are 13.4 studs long and count from their
-- middle, so they are unchanged; a 16.4-stud Row B car gets 1.5 studs, a 21-stud Row C car 3.8.
function Reel.trim(length)
	return math.max(0, length / 2 - 6.7)
end

-- Surge schedule for one reel: {start, length} pairs in seconds after the hook lands.
function Reel.surges(cfg, rng, span)
	local list = {}
	local at = cfg.first[1] + rng:NextNumber() * (cfg.first[2] - cfg.first[1])
	while at < span do
		table.insert(list, {at, cfg.surge})
		at = at + cfg.surge + cfg.every[1] + rng:NextNumber() * (cfg.every[2] - cfg.every[1])
	end
	return list
end

function Reel.new(R, cfg, surges)
	return {R = R, cfg = cfg, surges = surges, tension = R.start, progress = 0, slackT = 0, time = 0}
end

-- 0 calm, 1 revving (a surge is coming), 2 surging.
function Reel.phase(s, at)
	local warn = s.cfg.warn or s.R.warn
	for _, v in ipairs(s.surges) do
		if at >= v[1] and at < v[1] + v[2] then return 2 end
		if at >= v[1] - warn and at < v[1] then return 1 end
	end
	return 0
end

-- Advance by dt with the reel held or not. leeway widens the green zone and the snap point (the
-- server allows for network delay). Returns "landed", "snapped", "slipped" or nil.
function Reel.step(s, dt, hold, leeway)
	leeway = leeway or 0
	local R, cfg = s.R, s.cfg
	-- A profile can set its own slackDrag and surgeDrag (progress lost per second).
	local slackDrag, surgeDrag = cfg.slackDrag or R.slackDrag, cfg.surgeDrag or R.surgeDrag
	s.time = s.time + dt
	local surge = Reel.phase(s, s.time) == 2
	-- Held, the cable settles at holdLevel (inside every green zone); let go, it eases off. A
	-- surge pulls hard on a held cable, and only a little (giveLine) on one let out.
	local goal = hold and R.holdLevel or 0
	local pull = surge and cfg.force * (hold and 1 or R.giveLine) or 0
	s.tension = math.max(0, s.tension + ((goal - s.tension) * (hold and R.grip or R.ease) + pull) * dt)
	if cfg.noSnap then s.tension = math.min(s.tension, R.snap - 1) end
	local g = cfg.green
	if hold and s.tension >= g[1] - leeway and s.tension <= g[2] + leeway then
		s.progress = s.progress + cfg.rate * dt
	end
	if s.tension < R.slack then
		s.slackT = s.slackT + dt
		s.progress = s.progress - slackDrag * dt
	else
		s.slackT = 0
	end
	if surge and not hold then s.progress = s.progress - surgeDrag * dt end
	s.progress = math.max(0, s.progress)
	if s.progress >= 100 then return "landed" end
	if s.tension >= R.snap + leeway then return "snapped" end
	if s.slackT >= (cfg.slipAfter or R.slipAfter) or s.time >= R.maxTime then return "slipped" end
	return nil
end

return Reel