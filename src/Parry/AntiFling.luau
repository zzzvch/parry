--!nonstrict
-- Stops players from throwing each other.
-- "passThrough": players walk through each other, so there is nothing to throw with.
-- "solid": they bump. Whoever spins fast enough to throw stops touching players, and a player who may have been thrown is
-- not blamed for where they went.

local AntiFling = {}

local USUAL = "Default"
local PLAYER, APART = "ParryPlayer", "ParryApart"

local function closest(a, b)
	local line = b - a
	local length = line:Dot(line)
	local t = if length > 0 then math.clamp(-a:Dot(line) / length, 0, 1) else 0
	return (a + line * t).Magnitude
end

-- deps:
--   clock() -> seconds
--   state(player) -> { position, look, angular, ping } or nil
--   register(group), collide(groupA, groupB, on)
--   parts(character) -> list of parts, watch(character, onPart) -> connection
--   allowed(player) -> the game is moving them
--   strike(player, kind, reason)
function AntiFling.new(settings, deps)
	local records = {}
	local self = {}
	local mode = settings.mode
	local on, solid = mode == "passThrough" or mode == "solid", mode == "solid"
	assert(on or mode == "off", `Parry: unknown AntiFling.mode "{mode}"`)

	if on then
		deps.register(PLAYER)
		deps.register(APART)
		deps.collide(PLAYER, PLAYER, solid)
		deps.collide(PLAYER, APART, false)
		deps.collide(APART, APART, false)
	end

	-- A group the game chose for a part stays.
	local function put(part, group)
		local now = part.CollisionGroup
		if now == USUAL or now == PLAYER or now == APART then
			part.CollisionGroup = group
		end
	end

	local function regroup(record)
		for _, part in deps.parts(record.character) do
			put(part, if record.apartSince then APART else PLAYER)
		end
	end

	local function part(player)
		local record, now = records[player], deps.clock()
		if record then
			record.apartUntil = now + settings.apartSeconds
			if not record.apartSince then
				record.apartSince = now
				regroup(record)
			end
		end
	end

	-- Their devices hear late that two players no longer touch.
	local function touchable(record)
		if not record.apartSince then
			return true
		end
		local state = deps.state(record.player)
		return deps.clock() - record.apartSince < settings.apartDelay + 2 * (state and state.ping or 0)
	end

	local function drop(player, restore)
		local record = records[player]
		if not record then
			return
		end
		record.connection:Disconnect()
		if restore then
			for _, it in deps.parts(record.character) do
				put(it, USUAL)
			end
		end
		records[player] = nil
	end

	-- Every frame, with the player's body now. A new body starts afresh.
	function self.follow(player, character)
		if not on then
			return
		end
		local record = records[player]
		if record and record.character ~= character then
			drop(player)
			record = nil
		end
		if not character then
			return
		end
		if not record then
			record = { player = player, character = character, turned = 0, own = 0, seenAt = -math.huge }
			records[player] = record
			record.connection = deps.watch(character, function(it)
				if it.CollisionGroup == USUAL then
					it.CollisionGroup = if record.apartSince then APART else PLAYER
				end
			end)
			regroup(record)
		elseif record.apartSince and deps.clock() >= record.apartUntil then
			record.apartSince = nil
			regroup(record)
		end
	end

	-- Every frame: a spin is too quick to see at the pace movement is looked at.
	function self.spin(player, dt)
		local record = records[player]
		if not solid or not record then
			return
		end
		local state = deps.state(player)
		if not state or deps.allowed(player) then
			record.turned, record.look = 0, nil
			return
		end
		local now, spin, look = deps.clock(), state.angular.Magnitude, state.look
		local turning = false
		if not (spin > settings.spinSpeed and spin < math.huge) then
			record.turned = 0
		elseif record.look and (record.look - look).Magnitude > 1e-3 then
			-- A body that hasn't turned since the last frame is only a device that sends nothing.
			record.turned += spin * math.clamp(dt, 0, 0.05)
			turning = true
		end
		record.look = look
		if record.turned <= settings.spinTurns * 2 * math.pi then
			return
		end
		part(player)
		-- A thrown player tumbles too. Only who goes on once nothing can touch them did it themselves.
		if turning and now > record.apartSince + settings.spinSettle + 2 * (state.ping or 0) then
			if now - record.seenAt > 0.5 then
				record.ownAt = now
			end
			record.own, record.seenAt = now - record.ownAt, now
			if record.own >= settings.spinSeconds then
				deps.strike(player, "spin", "spun to throw others")
			end
		end
	end

	-- Before movement is judged: notes who came close enough to touch whom. It asks whether their step passed where you
	-- were, so one who rushes past and is put back still counts, and one who teleports to you never counts as thrown.
	function self.look(players)
		if not solid then
			return
		end
		local now, close = deps.clock(), {}
		for _, player in players do
			local record, state = records[player], deps.state(player)
			if record and state and state.position.Magnitude < math.huge then
				local from = record.position or state.position
				table.insert(close, { record = record, from = from, to = state.position, touchable = touchable(record) })
			end
		end
		for _, a in close do
			for _, b in close do
				if a ~= b and a.touchable and b.touchable and closest(b.from - a.from, b.to - a.from) <= settings.touchDistance then
					a.record.touched, a.record.toucher = now, b.record.player
				end
			end
		end
	end

	-- After movement has been judged, so that only places that passed are remembered.
	function self.keep(players)
		if not solid then
			return
		end
		for _, player in players do
			local record, state = records[player], deps.state(player)
			if record and state and state.position.Magnitude < math.huge then
				record.position = state.position
			end
		end
	end

	-- Whether somebody may have thrown them. If so the two stop touching, and what they do after that counts.
	function self.thrown(player)
		local record = records[player]
		if not solid or not record or not touchable(record) then
			return false
		end
		if not record.touched or deps.clock() - record.touched > settings.touchSeconds then
			return false
		end
		part(player)
		part(record.toucher)
		return true
	end

	function self.forget(player)
		drop(player)
	end

	function self.stop()
		for player in records do
			drop(player, true)
		end
	end

	function self.size()
		local n = 0
		for _ in records do
			n += 1
		end
		return n
	end

	return self
end

return AntiFling
