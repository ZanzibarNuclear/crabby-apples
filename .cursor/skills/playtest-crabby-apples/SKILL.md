---
name: playtest-crabby-apples
description: >-
  Play-test Crabby Apples by playing both complete variants through every
  designed level and every core scenario. Use when asked to play-test, look
  for gameplay bugs, or verify that the game rules hold.
---

# Play-test Crabby Apples

Play the game. Scripted setup may reach a hard scenario faster, but it does not replace playing. Do not call the play-test finished while any required item below is still unplayed.

Read `docs/playtest-guide.md` for controls, expected rules, and notes from earlier sessions. Update that guide when a session teaches a better check.

## Scope

Play both complete variants:

| Key | Variant |
| --- | --- |
| 1 | 2D Basic |
| 2 | 2D Physics |

Key 3 is a 3D placeholder. Play it only when asked. Fun With Physics is a separate experiment. Play it only when asked.

Work on a separate play-test-and-fix branch unless the user names another branch. Do not merge to main unless asked.

## Required play

Do all of this in **both** variants:

1. Boot, or switch to the variant, and confirm a board, the Shoveler, and the level apples appear.
2. Play every designed level in `levels/levels.tres` (Level 1 through Level 7).
3. On those levels, try each core scenario at least once per variant:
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
4. After Level 7, open the random-level offer once. Accept or decline is enough to see that the offer appears.

A time budget is not permission to skip an item. If time runs out, stop and list every unplayed variant, level, and scenario. Do not describe the play-test as complete.

## How to play a level

- Start the level and confirm apples wait until the Shoveler first moves.
- Move, climb, dig, trap, and smash with the real keys.
- Watch score, lives, death pose, and whether harmless apples stay harmless.
- If a needed setup is slow or rare, use a short script to open a hole or call `steer_to(cell)`, then keep watching the live game. Repeat the same setup on the other variant.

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
- bugs found and fixes made
- anything still unplayed
