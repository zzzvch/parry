--!nonstrict
-- Parry: a server-side anti-cheat for Roblox. It puts players back and reports. It never punishes.
--
--	local Parry = require(game.ServerScriptService.Parry)
--	Parry.Flagged:Connect(function(flag) end)
--	Parry.start()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")

local Settings = require(script.Settings)
local Movement = require(script.Movement)
local AntiFling = require(script.AntiFling)
local Strikes = require(script.Strikes)

local flagged = Instance.new("BindableEvent")

local Parry = {}
Parry.Flagged = flagged.Event

local running = nil

local function root(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function state(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local part = root(player)
	if not humanoid or not part or not character.Parent or humanoid.Health <= 0 then
		return nil
	end
	local doing = humanoid:GetState()
	local frame = part.CFrame
	return {
		character = character,
		position = frame.Position,
		look = frame.LookVector,
		angular = part.AssemblyAngularVelocity,
		ping = player:GetNetworkPing(),
		walkSpeed = humanoid.WalkSpeed,
		-- Only the server can anchor a body for everyone, so an anchored one is the game's doing.
		seated = humanoid.SeatPart ~= nil or part.Anchored,
		climbing = doing == Enum.HumanoidStateType.Climbing,
		swimming = doing == Enum.HumanoidStateType.Swimming,
		groundRay = part.Size.Y / 2 + humanoid.HipHeight + 3,
	}
end

local function write(player, frame)
	local part = root(player)
	if part then
		part.CFrame = frame
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
	end
end

local function putBack(player, position)
	local part = root(player)
	if part then
		write(player, CFrame.new(position) * part.CFrame.Rotation)
	end
end

local function raycast(origin, direction, character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true -- nobody can stand on a trigger zone
	local hit = workspace:Raycast(origin, direction, params)
	return hit and hit.Instance:GetVelocityAtPosition(hit.Position)
end

-- A player's parts leave "Default" for this group, so it has to collide with whatever "Default" collides with.
local function register(group)
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
	for _, other in PhysicsService:GetRegisteredCollisionGroups() do
		local on = PhysicsService:CollisionGroupsAreCollidable("Default", other.name)
		PhysicsService:CollisionGroupSetCollidable(group, other.name, on)
	end
end

local function parts(character)
	local list = {}
	for _, it in character:GetDescendants() do
		if it:IsA("BasePart") then
			table.insert(list, it)
		end
	end
	return list
end

local function watch(character, onPart)
	return character.DescendantAdded:Connect(function(it)
		if it:IsA("BasePart") then
			onPart(it)
		end
	end)
end

local function merge(base, changes)
	local result = table.clone(base)
	for key, value in changes or {} do
		assert(result[key] ~= nil, `Parry: there is no setting called "{key}"`)
		result[key] = if type(value) == "table" then merge(result[key], value) else value
	end
	return result
end

function Parry.start(changes)
	if running then
		warn("Parry is already running. Call Parry.stop first to change settings.")
		return
	end
	local settings = merge(Settings, changes)
	local strikes = Strikes.new({
		clock = os.clock,
		millis = function()
			return DateTime.now().UnixTimestampMillis
		end,
		rules = settings.Strikes,
		flag = function(flag)
			flagged:Fire(flag)
		end,
	})
	local movement, antiFling
	movement = Movement.new(settings, {
		clock = os.clock,
		state = state,
		raycast = raycast,
		putBack = putBack,
		teleport = write,
		thrown = function(player)
			return antiFling.thrown(player)
		end,
		strike = strikes.strike,
	})
	antiFling = AntiFling.new(settings.AntiFling, {
		clock = os.clock,
		state = state,
		register = register,
		collide = function(a, b, on)
			PhysicsService:CollisionGroupSetCollidable(a, b, on)
		end,
		parts = parts,
		watch = watch,
		allowed = movement.allowed,
		strike = strikes.strike,
	})

	-- One player's fault must not leave the others unchecked. Each message is shown once.
	local told = {}
	local function try(what, ...)
		local ok, message = pcall(what, ...)
		if not ok and not told[message] then
			told[message] = true
			warn("Parry could not check somebody:", message)
		end
	end

	local tracked, waited = {}, 0
	local connections = {
		Players.PlayerAdded:Connect(function(player)
			tracked[player] = true
		end),
		Players.PlayerRemoving:Connect(function(player)
			tracked[player] = nil
			movement.forget(player)
			antiFling.forget(player)
			strikes.forget(player)
		end),
		RunService.Heartbeat:Connect(function(dt)
			for player in tracked do
				try(antiFling.follow, player, player.Character)
				try(antiFling.spin, player, dt)
			end
			waited += dt
			if waited < settings.Interval - 1e-6 then
				return
			end
			waited = 0
			local list = {}
			for player in tracked do
				table.insert(list, player)
			end
			try(antiFling.look, list)
			for _, player in list do
				try(movement.sample, player)
			end
			try(antiFling.keep, list)
		end),
	}
	for _, player in Players:GetPlayers() do
		tracked[player] = true
	end

	running = {
		movement = movement,
		antiFling = antiFling,
		strikes = strikes,
		connections = connections,
		tracked = tracked,
	}
end

-- This player may move like this for a while: a dash, a launch pad, a fling tool. Does nothing before start.
function Parry.allow(player, seconds)
	-- Not for somebody who has left, or they would be remembered for good.
	if running and player.Parent then
		running.movement.allow(player, seconds)
	end
end

-- Teleports a player so that Parry knows of it. Before start it only teleports.
function Parry.move(player, frame)
	if running and player.Parent then
		running.movement.move(player, frame)
	else
		write(player, frame)
	end
end

function Parry.stop()
	if not running then
		return
	end
	for _, connection in running.connections do
		connection:Disconnect()
	end
	running.antiFling.stop()
	table.clear(running.tracked)
	running = nil
end

-- How many players each part remembers, for tests and for looking for leaks.
function Parry.size()
	if not running then
		return { movement = 0, antiFling = 0, strikes = 0 }
	end
	return {
		movement = running.movement.size(),
		antiFling = running.antiFling.size(),
		strikes = running.strikes.size(),
	}
end

return Parry
