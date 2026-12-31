---
name: playtest-crabby-apples
description: >-
  Play-test Crabby Apples by playing both complete variants through every
  designed level and every core scenario. Use when asked to play-test, look
  for gameplay bugs, or verify that the game rules hold.
---

# Play-test Crabby Apples

Play the game. Use the test level setup and the steer strategy to control a scenario. Then play normally as well. Scripted control does not replace watching the live game, and it does not test the normal apple strategies.

Read `docs/playtest-guide.md` for controls, expected rules, and notes from earlier sessions. Update that guide when a session teaches a better check.

## Scope

Play both complete variants:

| Key | Variant |
| --- | --- |
| 1 | 2D Basic |
| 2 | 2D Physics |

Key 3 is a 3D placeholder. Play it only when asked. Fun With Physics is a separate experiment. Play it only when asked.

Work on a separate play-test-and-fix branch unless the user names another branch. Do not merge to main unless asked.

## Test controls

Two tools make a scenario repeatable.

**Test level.** A `LevelDefinition` chooses the Shoveler cell and the apple list. Each `AppleSpawn` sets kind, floor, column, and facing. Build a level with the apples and Shoveler the scenario needs, then start that round. Both variants spawn from the current `LevelDefinition`:

- 2D Basic: `CrabbySpawnBasic2D` places the level apples. The host places the Shoveler from `shoveler_floor` and `shoveler_column`.
- 2D Physics: `spawn_shoveler` and `spawn_apple` do the same.

Designed rounds live in `levels/levels.tres`. The Crabby Levels editor shows a level as a grid. A test level can also be built in a script and assigned as the round to play. Do not leave a test level in `levels/levels.tres` unless the user asked to change the designed rounds.

**Steer strategy.** Gameplay never assigns this. Call `steer_to(cell)` on an apple:

- 2D Basic: `CrabbyBasic2D.steer_to`, which uses `SeekMoveBasic2D`
- 2D Physics: `CrabbyApplePhysics2D.steer_to`, which uses `SeekMovePhysics2D`

The apple walks and climbs toward that cell. A hole is a legal target, so a test can send the apple into a trap on purpose. Call `begin()` first if the apple is still waiting. Green apples skip their opening face-the-Shoveler turn while seek is active.

Use a test level plus `steer_to` when the scenario needs a known layout and a known apple path: trap, taken hole, drop-smash, chain smash, stun, or escape.

## Required play

Do all of this in **both** variants:

1. Boot, or switch to the variant, and confirm a board, the Shoveler, and the level apples appear.
2. Play every designed level in `levels/levels.tres` (Level 1 through Level 7).
3. On those levels, or on a test level built for the case, try each core scenario at least once per variant:
   - walk and climb
   - dig a hole
   - trap an apple
   - smash a stuck apple
   - drop onto a stuck apple
   - chain smash, when a falling apple can land on a stuck apple
   - apple escape after the wriggle
   - death from a live apple
   - retry after death
   - level clear
4. Play normally, without `steer_to`, so rotten random movement, golden line-of-sight, and green guided-missile movement actually run. Watch for unusual behavior.
5. After Level 7, open the random-level offer once. Accept or decline is enough to see that the offer appears.

A time budget is not permission to skip an item. If time runs out, stop and list every unplayed variant, level, and scenario. Do not describe the play-test as complete.

## How to play a level

- Start the level and confirm apples wait until the Shoveler first moves.
- Move, climb, dig, trap, and smash with the real keys.
- Watch score, lives, death pose, and whether harmless apples stay harmless.
- For a controlled case, set up the test level, open any needed hole, and steer the apple. Then keep watching the live game. Repeat the same setup on the other variant.
- Also play at least one stretch of each variant with the normal apple strategies and no steering.

## What counts as a bug

A bug is behavior that breaks a shared rule, or a rule that holds in one variant and fails in the other.

Known differences are not bugs by themselves:

- Basic falls at constant speed. Physics falls under gravity.
- Basic bumps reverse or stop. Physics stops.
- Physics smash leaves the hole open until the apple passes.

When something looks wrong, read the matching host, apple, and board scripts before changing code. Shared round rules live in `shared/crabby_round.gd`.

## Done means

The play-test is finished only when every required item has been tried in both variants, found bugs are fixed or listed, and the report says what was played, what failed, and what was fixed.

The report must include:

- both variants
- every designed level
- every core scenario
- which cases used a test level and `steer_to`
- which cases were normal play of the real apple strategies
- bugs found and fixes made
- anything still unplayed
