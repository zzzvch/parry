--!nonstrict
-- Speed, fly and teleport checks. A changed copy of MoveCheck (MIT, see THIRD_PARTY.md).
--
-- A player earns distance to spend at their WalkSpeed and moving spends it, so a lag spike spends what was saved up and a
-- long cheat runs out. Their own device moves their body, so after the server moves it, old places can still arrive.

local Movement = {}

local NEAR, NEAR_HEIGHT = 8, 20 -- this close to where they were sent, they have arrived
local EXACT = 0.01 -- closer than this it is only the server reading back what it wrote
local MOVE_WINDOW = 10 -- how long a slow device may send the place the game moved them from
local BACK_WINDOW = 1 -- the same after Parry put them back
local LAG_SHORT, LAG_LONG = 0.25, 5 -- a silence this long, and a jump after it, is what lag looks like
local FOOT = 1.5 -- studs sideways for the four extra ground rays

local REASONS = { speed = "moved too fast", teleport = "teleported", fly = "flew" }
local SPOTS = {
	Vector3.zero,
	Vector3.new(FOOT, 0, 0),
	Vector3.new(-FOOT, 0, 0),
	Vector3.new(0, 0, FOOT),
	Vector3.new(0, 0, -FOOT),
}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z).Magnitude
end

local function near(a, b)
	return flat(a - b) <= NEAR and math.abs(a.Y - b.Y) <= NEAR_HEIGHT
end

-- Whether `position` is back at one of the places a window was opened for, allowing for having walked on from there.
local function atOld(window, position, rate, now)
	if near(position, window.to) then
		return false
	end
	for _, old in window.olds do
		if flat(position - old) <= 6 + rate * (now - window.at) and math.abs(position.Y - old.Y) <= NEAR_HEIGHT then
			return true
		end
	end
	return false
end

-- deps:
--   clock() -> seconds
--   state(player) -> { character, position, walkSpeed, seated, climbing, swimming, groundRay } or nil
--   raycast(origin, direction, character) -> velocity of the floor that was hit, or nil
--   putBack(player, position), teleport(player, cframe)
--   thrown(player) -> true if somebody may have thrown them
--   strike(player, kind, reason)
function Movement.new(settings, deps)
	local records, allowed, bodies = {}, {}, {}
	local self = {}

	local function rateFor(state)
		return math.max(state.walkSpeed or 16, settings.Speed.floor) * settings.Speed.tolerance
	end

	local function fresh(state, now)
		return {
			character = state.character,
			position = state.position,
			time = now,
			changed = now,
			lastGood = state.position,
			air = 0,
			climbed = 0,
			hung = 0,
		}
	end

	-- Nothing saved up and no time in the air.
	local function clear(record)
		record.credit, record.rise, record.air, record.climbed, record.hung = nil, nil, 0, 0, 0
	end

	local function ground(position, state)
		local down = Vector3.new(0, -math.max(settings.Fly.groundRay, state.groundRay or 0), 0)
		for _, spot in SPOTS do
			local velocity = deps.raycast(position + spot, down, state.character)
			if velocity then
				return velocity
			end
		end
		return nil
	end

	function self.allow(player, seconds)
		seconds = tonumber(seconds)
		if not seconds or not (seconds > 0) then
			return
		end
		local untilAt = deps.clock() + math.min(seconds, settings.MaxAllow)
		allowed[player] = math.max(allowed[player] or 0, untilAt)
	end

	function self.allowed(player)
		return (allowed[player] or 0) > deps.clock()
	end

	function self.move(player, cframe)
		local state = deps.state(player)
		deps.teleport(player, cframe)
		if not state then
			return
		end
		local now, to = deps.clock(), cframe.Position
		local record = records[player]
		if not record or record.character ~= state.character then
			record = fresh(state, now)
			records[player] = record
		end
		-- Moved twice in a row, a slow device may still send either of the earlier places.
		local moved = record.moved
		local olds = if moved and now < moved.untilAt then moved.olds else {}
		table.insert(olds, state.position)
		record.moved = { olds = olds, to = to, at = now, untilAt = now + MOVE_WINDOW }
		record.back = nil
		record.position, record.time, record.lastGood = to, now, to
		clear(record)
	end

	function self.sample(player)
		local now = deps.clock()
		local state = deps.state(player)
		if not state then
			records[player] = nil
			return
		end
		local position = state.position
		local record = records[player]
		-- NaN or endless is no place to look at, and no reason to start afresh. This way round NaN also fails.
		if not (position.Magnitude < math.huge) then
			if record then
				record.time = now
			end
			return
		end
		if not record or record.character ~= state.character then
			records[player] = fresh(state, now)
			-- Once per body, whatever its device does to be looked at afresh.
			if bodies[player] ~= state.character then
				bodies[player] = state.character
				self.allow(player, settings.SpawnGrace)
			end
			return
		end
		local dt = now - record.time
		if dt <= 0 then
			return
		end

		local previous = record.position
		local delta = position - previous
		local silence = now - record.changed
		if delta.Magnitude > 0.05 then
			record.changed = now
		end
		record.position, record.time = position, now

		-- The server stood still. Whoever the game moved just before may hear of it only now, though their time is up.
		if dt > 1 and (allowed[player] or 0) > now - dt then
			allowed[player] = math.max(allowed[player], now + 2)
		end
		if state.seated or (allowed[player] or 0) > now then
			-- The game vouches for this movement.
			record.wasAllowed = record.wasAllowed or (allowed[player] or 0) > now
			record.lastGood = position
			clear(record)
			return
		end

		local rate = rateFor(state)
		local riseRate = rate * settings.Fly.riseFactor
		if record.wasAllowed then
			-- Nothing saved up carries over. Half a second's worth is enough to walk or finish a jump.
			record.wasAllowed = false
			record.credit, record.rise = rate * 0.5, riseRate * 0.5
		end

		local moved = record.moved
		if moved then
			local exact = (position - moved.to).Magnitude <= EXACT
			if now >= moved.untilAt or (not exact and near(position, moved.to)) then
				record.moved = nil -- their device has arrived, or has had long enough
			elseif atOld(moved, position, rate, now) then
				record.position = moved.to
				deps.putBack(player, moved.to)
				return
			elseif exact then
				record.air = 0 -- their device hasn't spoken yet, so they may be "standing" in the air
				return
			end
		end
		local back = record.back
		if back and (now >= back.untilAt or ((position - back.to).Magnitude > EXACT and near(position, back.to))) then
			record.back = nil
		end

		local floor = ground(position, state)
		local burst = settings.Speed.burstSeconds
		-- A long gap between looks (server hitch) earns a full gap of movement.
		local cap = math.max(rate * burst, rate * dt)
		local riseCap = math.max(riseRate * burst, riseRate * dt)
		local credit = math.min(cap, (record.credit or rate * burst) + rate * dt)
		local rise = math.min(riseCap, (record.rise or riseRate * burst) + riseRate * dt)

		local carried = (floor or Vector3.zero) * dt
		-- Whichever is less: a loose part that is thrown past under somebody's feet doesn't make them fast.
		local horizontal = math.min(flat(delta), flat(delta - carried))
		local up = math.max(0, math.min(delta.Y, delta.Y - carried.Y))
		credit -= horizontal
		rise -= up

		-- In the air and not falling. Only their own device says that they climb, swim or have gone quiet, so each is
		-- only trusted for a while.
		local fly = settings.Fly
		local seen = math.min(dt, 0.5) -- after a server standstill nobody knows what they did
		if floor or delta.Y / dt <= -fly.fallSpeed then
			record.air, record.climbed, record.hung = 0, 0, 0
		elseif (state.climbing or state.swimming) and record.climbed < fly.climbSeconds then
			record.climbed += seen
		elseif delta.Magnitude < 0.05 and record.hung < fly.hangSeconds then
			record.hung += seen
		else
			record.air += seen
		end

		-- A check that is off lets it through and forgets it.
		local kind = nil
		if credit < 0 then
			local found = if horizontal > cap then "teleport" else "speed"
			if settings[if found == "teleport" then "Teleport" else "Speed"].on then
				kind = found
			else
				credit = nil
			end
		end
		if not kind and rise < 0 then
			local found = if up > riseCap then "teleport" else "fly"
			if settings[if found == "teleport" then "Teleport" else "Fly"].on then
				kind = found
			else
				rise = nil
			end
		end
		if not kind and record.air >= fly.airSeconds then
			if fly.on then
				kind = "fly"
			else
				record.air = 0
			end
		end

		if not kind then
			record.credit, record.rise = credit, rise
			if floor then
				record.lastGood = position
			end
			return
		end

		-- The step that is undone costs nothing, but there is no new credit.
		record.credit = if credit then credit + horizontal else nil
		record.rise = if rise then rise + up else nil
		record.air = 0

		local excused = record.back ~= nil and atOld(record.back, position, rate, now)
		if not excused and delta.Magnitude > 0.05 then
			excused = silence > LAG_SHORT and silence <= LAG_LONG and delta.Magnitude <= rate * silence + 4
		end
		if not excused then
			excused = deps.thrown(player)
		end
		if not excused then
			deps.strike(player, kind, REASONS[kind])
		end

		record.position = record.lastGood
		-- Never renewed while open, or somebody who jumps again and again would never get a strike.
		if not record.back then
			record.back = { olds = { position }, to = record.lastGood, at = now, untilAt = now + BACK_WINDOW }
		end
		deps.putBack(player, record.lastGood)
	end

	function self.forget(player)
		records[player], allowed[player], bodies[player] = nil, nil, nil
	end

	function self.size()
		local seen = {}
		for player in records do
			seen[player] = true
		end
		for player in allowed do
			seen[player] = true
		end
		local n = 0
		for _ in seen do
			n += 1
		end
		return n
	end

	return self
end

return Movement
