--!strict
-- Every number Parry uses. Change them here, or pass only what differs to Parry.start.
-- Distances are studs, times are seconds.

return {
	Interval = 0.1, -- how often movement is looked at
	MaxAllow = 10, -- the longest Parry.allow lasts
	SpawnGrace = 1, -- a new body isn't checked for this long, because games move it to its spawn

	Speed = {
		on = true,
		tolerance = 1.3, -- how much faster than WalkSpeed is still fine
		burstSeconds = 1.5, -- movement a player can save up, so lag passes
		floor = 8, -- lowest WalkSpeed used, so a stunned player can still be pushed
	},
	Teleport = {
		on = true, -- one step longer than anything saved up
	},
	Fly = {
		on = true,
		riseFactor = 1.5, -- upward allowance as a multiple of the sideways one
		airSeconds = 2, -- in the air and not falling for this long
		fallSpeed = 10, -- this fast downward counts as falling
		groundRay = 6, -- ground this far under the root still counts (long legs get more)
		hangSeconds = 3, -- a device that sends nothing mid-jump is trusted this long
		climbSeconds = 10, -- climbing and swimming are only trusted this long in the air
	},

	AntiFling = {
		mode = "passThrough", -- "passThrough", "solid" or "off"
		-- the rest is for "solid"
		spinSpeed = 60, -- radians per second
		spinTurns = 1.25, -- turns at that speed before it is a spin
		spinSettle = 1, -- the spin a thrown player is left with has this long to stop
		spinSeconds = 1, -- spinning this long after that is a strike
		touchDistance = 6, -- between two root parts
		touchSeconds = 1, -- how long after a touch a jump is put down to it
		apartSeconds = 5, -- how long two players stop touching
		apartDelay = 0.5, -- before their devices have surely heard of it
	},

	Strikes = {
		speed = { strikes = 4, within = 30 },
		teleport = { strikes = 3, within = 60 },
		fly = { strikes = 3, within = 60 },
		spin = { strikes = 3, within = 60 },
	},
}
