-- A pretend Roblox, just big enough to run the shipped modules: a flat floor, players, a clock and the services.
-- Every test gets its own, and loads Parry afresh from src/.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local FRAME = 1 / 60

local function signal()
	local handlers = {}
	local self = {}
	function self:Connect(handler)
		local connection = {}
		handlers[connection] = handler
		function connection:Disconnect()
			handlers[connection] = nil
		end
		return connection
	end
	function self:Fire(...)
		for _, handler in table.clone(handlers) do
			handler(...)
		end
	end
	function self:count()
		local n = 0
		for _ in handlers do
			n += 1
		end
		return n
	end
	return self
end

local function newPart(name, frame, group)
	return {
		Name = name,
		CFrame = frame or CFrame.new(0, 0, 0),
		CollisionGroup = group or "Default",
		AssemblyLinearVelocity = Vector3.zero,
		AssemblyAngularVelocity = Vector3.zero,
		Size = Vector3.new(2, 2, 1),
		Anchored = false,
		IsA = function(_, class)
			return class == "BasePart"
		end,
	}
end

local function newCharacter(position)
	local root = newPart("HumanoidRootPart", CFrame.new(position))
	local humanoid = { Health = 100, WalkSpeed = 16, HipHeight = 2, state = "Running" }
	function humanoid:GetState()
		return self.state
	end
	local parts = { root, newPart("Torso"), newPart("Hat", nil, "GameOwn") }
	local character = { Parent = true, DescendantAdded = signal(), root = root, humanoid = humanoid, parts = parts }
	function character:FindFirstChild(name)
		return if name == "HumanoidRootPart" then root else nil
	end
	function character:FindFirstChildOfClass(class)
		return if class == "Humanoid" then humanoid else nil
	end
	function character:GetDescendants()
		return parts
	end
	function character:add(name, group)
		local part = newPart(name, nil, group)
		table.insert(parts, part)
		self.DescendantAdded:Fire(part)
		return part
	end
	return character
end

return function(changes, options)
	options = options or {}
	local world = { time = 1000, flags = {}, players = {}, collisions = {}, warnings = {} }
	world.groups = { { name = "Default" }, { name = "Doors" } }
	world.collisions["Default/Doors"] = options.doors
	local heartbeat, added, removing = signal(), signal(), signal()
	local floor = newPart("Floor")
	world.floorVelocity = Vector3.zero
	function floor:GetVelocityAtPosition()
		return world.floorVelocity
	end

	local services = {
		Players = {
			PlayerAdded = added,
			PlayerRemoving = removing,
			GetPlayers = function()
				return table.clone(world.players)
			end,
		},
		RunService = { Heartbeat = heartbeat },
		PhysicsService = {
			RegisterCollisionGroup = function(_, name)
				table.insert(world.groups, { name = name })
			end,
			IsCollisionGroupRegistered = function(_, name)
				for _, group in world.groups do
					if group.name == name then
						return true
					end
				end
				return false
			end,
			GetRegisteredCollisionGroups = function()
				return table.clone(world.groups)
			end,
			CollisionGroupsAreCollidable = function(_, a, b)
				return world.collisions[a .. "/" .. b] ~= false
			end,
			CollisionGroupSetCollidable = function(_, a, b, on)
				world.collisions[a .. "/" .. b] = on
			end,
		},
	}
	local env = {
		Vector3 = Vector3,
		CFrame = CFrame,
		warn = function(...)
			-- Parry goes on after an error in a check. The tests must not.
			assert(not string.find((...), "could not check"), select(2, ...))
			table.insert(world.warnings, table.concat({ ... }, " "))
		end,
		game = {
			GetService = function(_, name)
				return assert(services[name], name)
			end,
		},
		workspace = {
			-- The ground is the plane y = 0.
			Raycast = function(_, origin, direction)
				if origin.Y >= 0 and origin.Y + direction.Y <= 0 then
					return { Instance = floor, Position = origin }
				end
				return nil
			end,
		},
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		Enum = {
			RaycastFilterType = { Exclude = "Exclude" },
			HumanoidStateType = { Climbing = "Climbing", Swimming = "Swimming" },
		},
		Instance = {
			new = function()
				local event = signal()
				return {
					Event = event,
					Fire = function(_, ...)
						event:Fire(...)
					end,
				}
			end,
		},
		os = {
			clock = function()
				return world.time
			end,
		},
		DateTime = {
			now = function()
				return { UnixTimestampMillis = math.floor(world.time * 1000) }
			end,
		},
	}

	local loaded = {}
	local names = { Settings = "Settings", Movement = "Movement", AntiFling = "AntiFling", Strikes = "Strikes" }
	local function load(name)
		if loaded[name] then
			return loaded[name]
		end
		local moduleEnv = table.clone(env)
		moduleEnv.script = names
		moduleEnv.require = load
		local source = fs.readFile(`src/Parry/{name}.luau`)
		loaded[name] = luau.load(source, { debugName = name, environment = moduleEnv, injectGlobals = true })()
		return loaded[name]
	end

	local Parry = load("init")
	world.Parry, world.Vector3, world.CFrame = Parry, Vector3, CFrame
	Parry.Flagged:Connect(function(flag)
		table.insert(world.flags, flag)
	end)

	local ids = 0
	-- Standing on the floor at x, z.
	function world.join(x, z)
		ids += 1
		local player = { Name = "p" .. ids, UserId = ids, Parent = true, ping = 0.05 }
		player.Character = newCharacter(Vector3.new(x or 0, 3, z or 0))
		function player:GetNetworkPing()
			return self.ping
		end
		table.insert(world.players, player)
		added:Fire(player)
		if not options.justSpawned then
			world.run(1.2) -- past SpawnGrace
		end
		return player
	end
	function world.leave(player)
		removing:Fire(player)
		player.Parent = nil
		table.remove(world.players, table.find(world.players, player))
	end
	function world.respawn(player, position)
		player.Character = newCharacter(position)
	end

	function world.position(player)
		return player.Character.root.CFrame.Position
	end
	-- What a player's own device says: where the body is, sideways from where it was.
	function world.say(player, position)
		local root = player.Character.root
		root.CFrame = CFrame.new(position) * root.CFrame.Rotation
	end
	function world.walk(player, x, y, z)
		world.say(player, world.position(player) + Vector3.new(x, y or 0, z or 0))
	end

	-- Runs `seconds`, one frame at a time. `each(t, dt)` plays the devices before the server looks.
	function world.run(seconds, each)
		for i = 1, math.floor(seconds / FRAME + 0.5) do
			world.time += FRAME
			if each then
				each(i * FRAME, FRAME)
			end
			heartbeat:Fire(FRAME)
		end
	end
	function world.connections()
		return heartbeat:count() + added:count() + removing:count()
	end
	function world.flagsFor(player, kind)
		local n = 0
		for _, flag in world.flags do
			if flag.player == player and (not kind or flag.kind == kind) then
				n += 1
			end
		end
		return n
	end

	if not options.stopped then
		Parry.start(changes)
	end
	return world
end
