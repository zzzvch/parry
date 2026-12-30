# Parry

A server-side anti-cheat for Roblox games: speed, teleport, fly and fling-by-spinning. It puts players back and reports
them. It never kicks, bans or slows anyone; what to do about a flag is up to your game. MIT, Two Left Studios.

**Not yet tested in Roblox Studio or a live game.** It passes its tests against a pretend Roblox only.

## Install
- Rojo: `rojo serve` in this folder (or copy `src/Parry` into your project under ServerScriptService).
- By hand: in ServerScriptService make a ModuleScript `Parry` with the code of `src/Parry/init.luau`, and inside it
  ModuleScripts `Settings`, `Movement`, `AntiFling` and `Strikes` from the files of the same names.

## Quick start
In a Script in ServerScriptService:
```lua
local Parry = require(game.ServerScriptService.Parry)
Parry.Flagged:Connect(function(flag)
	warn(flag.player.Name, flag.reason, flag.count)
end)
Parry.start({ AntiFling = { mode = "solid" } }) -- the table is optional
```

## Calls
| Call | What it does |
|---|---|
| `Parry.start(changes?)` | Starts. `changes` holds only the settings that differ |
| `Parry.move(player, cframe)` | Teleports a player. Use it for every teleport of yours, spawn points included |
| `Parry.allow(player, seconds)` | Dash, launch pad, fling tool: this player may move like this (10 s at most) |
| `Parry.stop()` | Stops and undoes its collision groups |
| `Parry.Flagged` | The event for flags |

`move` and `allow` are safe before `start` (`move` only teleports, `allow` does nothing).

## The flag
`{ player, userId, kind, reason, count, firstAt, lastAt, times }`. `kind` is `speed`, `teleport`, `fly` or `spin`.
`times` lists the strikes that made the flag, `count` is how many, `firstAt` and `lastAt` are its ends (Unix milliseconds).
Nothing is saved; store flags yourself if you want to keep them.

## Settings
All in `src/Parry/Settings.luau`, each with a comment.
- `Speed.on`, `Teleport.on`, `Fly.on`: switch a check off.
- `SpawnGrace`: a new body isn't checked for its first second, so your game can place it.
- `Strikes.<kind> = { strikes, within }`: that many strikes within that many seconds make a flag (one a second at most).

## Which anti-fling mode
| `AntiFling.mode` | Players | For |
|---|---|---|
| `passThrough` (default) | walk through each other | obbies, tycoons, simulators, anything where bumping doesn't matter |
| `solid` | bump; a spinner stops touching, a thrown player isn't blamed | fighting, tag, pushing games |
| `off` | nothing is changed | you handle it yourself (a thrown player may then be flagged) |

Parry only changes parts in the `Default` collision group, so groups your game sets are left alone. Its own groups copy what
`Default` collides with when it starts, so set up your collision groups before `Parry.start`.
`passThrough` doesn't cover parts you put in groups of your own.

A fling tool in a `solid` game: allow both before you throw.
```lua
Parry.allow(thrower, 1)
Parry.allow(victim, 4) -- until they have landed
-- now fling the victim
```

## Examples by style of game
The games named are only there to show the style. They don't use or endorse Parry, except that Parry grew out of the anti-cheat
in Swordfighting Legends.

| Style | Like | How to set Parry up | You still need your own check for |
|---|---|---|---|
| Sword and melee fights | Swordfighting Legends, Blox Fruits | `solid` if players should bump. `allow` for dashes and knockback | faked hits, reach, cooldowns |
| Shooters | RIVALS | `passThrough`. `allow` for slides and launch pads, `move` for each round's spawn | aimbots, shots through walls |
| Steal and run | Steal a Brainrot | `solid` if players block each other. `allow` whoever a fling tool or trap hits | who may take what, and from how far |
| Speed and obby | +1 Speed Keyboard Escape | `passThrough`. Raise `WalkSpeed` on the server, `move` to checkpoints | skipped stages, faked wins |
| Roleplay | Brookhaven, Adopt Me! | `passThrough`. `move` for house and map teleports | cars and anyone sitting in one, trades |
| Rounds | Murder Mystery 2 | `passThrough`. `move` everyone to the map and back | who sees whose role, faked hits |
| Survival and fishing | 99 Nights in the Forest, Fish It! | `passThrough`. `move` between islands or camps | boats, item and catch amounts |

Speed boosts have to set `WalkSpeed` on the server. Set only on the player's device, they look like a speed hack.

## What it can't catch (or gets wrong)
- Loose parts and vehicles that fling; anyone seated in a seat or vehicle is not checked.
- Walking slightly fast (under the 30% tolerance), and walking through walls.
- A fling without a spin the server can see.
- A cheat next to another player gets one free jump (no distance gained). Hovering perfectly still takes about 5 s to see.
- A throw that only shows more than a second after the touch, or a connection slower than 1 s after being put back,
  can cost an honest player a strike. One strike is not a flag.
- A teleport by your game without `Parry.move` or `allow` looks like a cheat's.

## Tests
With [Lune](https://github.com/lune-org/lune), in this folder: `lune run tests/run`

## Credit
The movement check is a changed copy of **MoveCheck** from
[studio-kits/roblox-agent-skills](https://github.com/studio-kits/roblox-agent-skills) (MIT). See `THIRD_PARTY.md`.
