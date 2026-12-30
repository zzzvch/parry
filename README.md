# Parry, branched from the anti-cheat made for [Swordfighting Legends](https://www.roblox.com/games/78505961511211/Swordfighting-Legends)

![Parry: a blocky fighter blocks a cheat with a shield](images/banner.png)

A server-side anti-cheat for Roblox games: speed hacks, flying, teleporting and flinging other players. It puts players back and reports
them. It never kicks, bans or slows anyone; what to do about a flag is up to your game. MIT, Two Left Studios.

**Where it stands:** the anti-cheat it comes from runs live in Swordfighting Legends and has put real exploiters back. Parry is
the bare-bones version, reworked to fit any game. It passes 44 automated tests. In Roblox Studio with two players, it caught speed hacks, flying and teleporting,
let `allow` and `move` through, and didn't flag an honest player. A spinning fling that threw a player 1,600 studs without Parry
moved them 2 studs with it, and only the flinger was flagged. That was one round in each mode, with one kind of fling. This
version hasn't run in a live game yet, so try it in yours before you act on its flags.

![1. Somebody cheats: speed, fly, teleport or fling. 2. Parry puts them back. 3. Your game gets a flag and decides what happens.](images/how-it-works.png)

## Install
- Rojo: `rojo serve` in this folder (or copy `src/Parry` into your project under ServerScriptService).
- By hand: in ServerScriptService make a ModuleScript `Parry` with the code of `src/Parry/init.luau`, and inside it
  ModuleScripts `Settings`, `Movement`, `AntiFling` and `Strikes` from the files of the same names.
- With a coding agent: point it at this repository and ask it to follow [`AGENTS.md`](AGENTS.md).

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

## Examples by type of game
| Type | How to set Parry up | You still need your own check for |
|---|---|---|
| Sword and melee fights | `solid` if players should bump. `allow` for dashes and knockback | faked hits, reach, cooldowns |
| Shooters | `passThrough`. `allow` for slides and launch pads, `move` for each round's spawn | aimbots, shots through walls |
| Steal and run | `solid` if players block each other. `allow` whoever a fling tool or trap hits | who may take what, and from how far |
| Speed and obby | `passThrough`. Raise `WalkSpeed` on the server, `move` to checkpoints | skipped stages, faked wins |
| Roleplay | `passThrough`. `move` for house and map teleports | cars and anyone sitting in one, trades |
| Rounds | `passThrough`. `move` everyone to the map and back | who sees whose role, faked hits |
| Survival and fishing | `passThrough`. `move` between islands or camps | boats, item and catch amounts |

Speed boosts have to set `WalkSpeed` on the server. Set only on the player's device, they look like a speed hack.

## What it can't catch (or gets wrong)
- Loose parts and vehicles that fling; anyone seated in a seat or vehicle is not checked.
- Walking slightly fast (under the 30% tolerance), and walking through walls.
- A fling without a spin the server can see.
- A teleporter can keep a short step, up to about 30 studs at normal walking speed: the same slack that lets lag pass.
- A cheat next to another player gets one free jump (no distance gained). Hovering perfectly still takes about 5 s to see.
- A throw that only shows more than a second after the touch, or a connection slower than 1 s after being put back,
  can cost an honest player a strike. One strike is not a flag.
- A teleport by your game without `Parry.move` or `allow` looks like a cheat's.

## Tests
With [Lune](https://github.com/lune-org/lune), in this folder: `lune run tests/run`

## Make your own version
Fork it and change what you like. `AGENTS.md` explains the files and the rules that keep honest players from being flagged.
Keep `LICENSE` and `THIRD_PARTY.md` in your copy.
