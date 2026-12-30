# Parry: guide for coding agents

Parry is a server-side anti-cheat for any Roblox game, in Luau. It puts players back and fires a flag. It never punishes.
Read `README.md` for the calls, the settings and the known limits. This file says how to add Parry to a game and how to change it.

## Add it to a game
1. Copy `src/Parry` into ServerScriptService as a ModuleScript `Parry` with its four child modules, plus `LICENSE` and
   `THIRD_PARTY.md` into the project. In Rojo, point `ServerScriptService.Parry` at the folder.
2. Set up the game's collision groups first. Then call `Parry.start` once, from one server Script.
3. Pick `AntiFling.mode` from the README's table of game types. If players don't need to bump, keep `passThrough`.
4. Search the game's code for everything that moves a player, and tell Parry about each one:
   - `PivotTo`, `SetPrimaryPartCFrame` or a root's `CFrame` for a teleport: use `Parry.move(player, cframe)` instead.
   - `LinearVelocity`, `VectorForce`, `BodyVelocity`, `ApplyImpulse`, `AssemblyLinearVelocity`, dashes, launch pads,
     knockback, fling tools: call `Parry.allow(player, seconds)` on the server just before, for as long as it lasts.
   - `WalkSpeed` set in a LocalScript: move it to the server, or it looks like a speed hack.
   Never let a client decide this: a remote that calls `allow` whenever a client asks switches Parry off for cheats.
5. Connect `Parry.Flagged` and log it. Don't kick or ban on one flag. Ask the game's owner before adding any punishment.
6. Test with two players in Studio (Test tab, local server). An honest player using every dash, teleport and tool must get no flag.

## Files
| File | What it does |
|---|---|
| `src/Parry/init.luau` | The public calls, and the only file that talks to Roblox's services |
| `src/Parry/Settings.luau` | Every number and switch |
| `src/Parry/Movement.luau` | Speed, fly and teleport, `allow` and `move` |
| `src/Parry/AntiFling.luau` | Collision groups, spin detection, who may have been thrown |
| `src/Parry/Strikes.luau` | Strikes within a time window become a flag |
| `tests/run.luau`, `tests/world.luau` | The tests, and the pretend Roblox they run in |

## Change it
- Fork or branch freely (MIT). Keep `LICENSE` and `THIRD_PARTY.md` in every copy.
- Run `lune run tests/run` in the project folder, after every change. Add a test for each new behavior, for an honest player and for a cheat.
- `Movement`, `AntiFling` and `Strikes` get the clock, the players' state and the put-back as functions. Keep Roblox calls in
  `init.luau`, or the tests can't reach the logic.
- New numbers go into `Settings.luau` with a comment.

## Rules that keep honest players clean
Each one is there because an honest player was, or would be, flagged without it. Don't remove one to make a test pass.
- A player's own device moves their body, so old places still arrive after the server moves it. A jump back to the old place is
  undone without a strike, for 10 seconds at most after `move` and 1 second after a put-back. Put-backs never renew that time.
- A jump no longer than they could have walked while their device was silent is lag, not a strike.
- In `solid` mode, somebody who was just touched may have been thrown: put back, no strike.
- A thrown player spins too. A spin is a strike only if it goes on once nobody can touch them.
- Positions from a client can be NaN or infinite. Compare so that NaN fails.
