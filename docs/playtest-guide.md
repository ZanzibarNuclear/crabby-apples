# Crabby Apples play-test guide

Living notes for playing 2D Basic and 2D Physics and spotting logic bugs. Update this file when a session teaches a better check.

The play-test procedure is `.cursor/skills/playtest-crabby-apples/SKILL.md`. Follow that skill. Do not call a play-test finished while any required variant, level, or scenario is still unplayed.

## What to play

Two complete variants share the same rules:

| Key | Variant | Scene |
| --- | --- | --- |
| 1 | 2D Basic | `2d-basic/crabby_apples.tscn` |
| 2 | 2D Physics | `2d-physics/crabby-physics.tscn` |
| 3 | 3D placeholder | `3d-basic/crabby-3d.tscn` |

Boot should load a playable board. Keys 1 and 2 switch variants.

## How to play

- Arrows walk and climb. Ground floor is solid. Brick floors can be dug.
- **D** digs the brick ahead. Three scoops open a hole.
- An apple that walks into an open hole falls, sticks, and wriggles for 10 seconds.
- **S** smashes a stuck apple. Dropping onto a stuck apple also knocks it through.
- A live apple that touches the Shoveler costs a life. Falling, stuck, escaping, stunned, and dying apples are harmless.
- **P** retries after a death, or asks to restart during play.
- Clear every apple: +20 and a life, up to 5.

Apple kinds:

- Rotten: random walk. Any knock-through splatters it. 10 points.
- Golden: chases when it sees the Shoveler. One-floor drop stuns. 20 points.
- Green: hunts at choices. Needs a three-floor drop to splat. 40 points.

## What to expect

- Apples wait until the Shoveler first walks or climbs.
- A hole is not a choice point. The apple walks to the hole, drops, and sticks.
- A second apple that finds the hole taken turns around.
- Partial holes slow the Shoveler and stop apples until they fill the brick.
- Death keeps the dead pose. Retry spends a reserve life and must not die again on spawn.
- Score never decreases. Lives start at 3.

Known variant differences, not bugs by themselves:

- Basic falls at constant 40 px/s. Physics falls under gravity.
- Basic bumps reverse or stop. Physics stops.
- Physics smash leaves the hole open until the apple passes.

## How to set up a scenario

Use a test level and the steer strategy when the case needs a known layout and a known apple path.

1. Build a `LevelDefinition` with the Shoveler cell and the apples the case needs. Each `AppleSpawn` sets kind, floor, column, and facing.
2. Start that round in the variant under test. Do not overwrite the designed rounds in `levels/levels.tres` unless asked.
3. Open a hole with the board dig API (`dig_step` in Basic, `dig` in Physics), three times.
4. Call `begin()` if the apple is still waiting, then `steer_to(cell)`. Gameplay never calls this. The apple walks and climbs toward the cell. A hole is a legal target.
5. Watch catch, harmlessness, score, and whether the Shoveler dies.
6. Repeat the same setup on the other variant. A rule that holds in one and fails in the other is a logic bug.

`steer_to` replaces the apple's normal strategy. Rotten random movement, golden line-of-sight, and green guided-missile movement must also be played normally, with no steering. Play normally as well to see if anything unusual happens.

## How to spot issues

Watch for:

- Boot with no board, or the wrong variant.
- An apple that should fall into a hole walking past it.
- A falling or stuck apple killing the Shoveler.
- Retry dying immediately.
- Score, lives, or level number jumping the wrong way.
- One variant obeying a rule the other breaks.
- Console errors, stall errors, or a frozen apple.

When something looks wrong, read the matching host, apple, and board scripts before changing code. Shared rules live in `shared/crabby_round.gd`. Variant movement lives under `2d-basic/` and `2d-physics/`.

## Session log

- Started from latest `main`. README still says boot loads 2D Physics. `main.gd` had `active_level = 3`, but `main.tscn` only has three scenes (indices 0–2), so boot loaded nothing.
- A hole-trap setup must pick a diggable brick. Level 1 apple at column 3 sits between ladders, so the neighbor cell cannot be dug.
- `steer_to(hole)` plus three digs caught the apple in both variants. The falling apple stayed harmless, and the Shoveler did not die.
- Retry after `die()` spent one life, respawned three apples, and did not kill the Shoveler again.
- When scripting retry, call `die()` on the Shoveler. Calling only `on_shoveler_caught()` leaves the Shoveler alive, so retry does not spend a life.
