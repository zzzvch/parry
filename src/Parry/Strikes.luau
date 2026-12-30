--!strict
-- One odd moment proves nothing, because lag looks the same. Several close together are a flag.

export type Rule = { strikes: number, within: number }
export type Deps = {
	clock: () -> number, -- seconds, for the window
	millis: () -> number, -- Unix milliseconds, for the flag
	rules: { [string]: Rule },
	flag: (flag: any) -> (),
}

local Strikes = {}

function Strikes.new(deps: Deps)
	local mine: { [any]: { [string]: { { at: number, millis: number } } } } = {}
	local self = {}

	function self.strike(player: any, kind: string, reason: string)
		local rule, now = deps.rules[kind], deps.clock()
		local kinds = mine[player] or {}
		mine[player] = kinds
		local list = kinds[kind] or {}
		kinds[kind] = list
		-- One bad moment can show up several times at once.
		if #list > 0 and now - list[#list].at < 1 then
			return
		end
		table.insert(list, { at = now, millis = deps.millis() })
		while now - list[1].at > rule.within do
			table.remove(list, 1)
		end
		if #list < rule.strikes then
			return
		end
		local times = {}
		for _, strike in list do
			table.insert(times, strike.millis)
		end
		table.clear(list)
		deps.flag({
			player = player,
			userId = player.UserId,
			kind = kind,
			reason = reason,
			count = #times,
			firstAt = times[1],
			lastAt = times[#times],
			times = times,
		})
	end

	function self.forget(player: any)
		mine[player] = nil
	end

	function self.size(): number
		local n = 0
		for _ in mine do
			n += 1
		end
		return n
	end

	return self
end

return Strikes
