# Crabby Apples

Throw-back to the dawn of personal computers.

## I. Introduction

Crabby Apples is a Godot 4.8 arcade game in the spirit of Apple Panic. Mutant apples roam a brick board. You play the Shoveler: dig holes, trap the apples, and smash them before they reach you.

The playable games are the **2D Basic** and **2D Physics** variants. **3D Basic** is a placeholder for a later version.

## II. Game Play

The board is six floors of diggable brick, joined by ladders. The ground floor is solid. Apples walk the floors and climb; a live apple that touches you costs a life. You start with three lives.

Dig with **D**. Three scoops open a hole. An apple that walks in falls, sticks, and wriggles. Smash a stuck apple with **S**. If you wait too long, it climbs out and fills the hole behind it. You can also drop onto a stuck apple to knock it through. A falling apple that lands on another stuck apple chains the smash.

Three kinds of apple:

- **Rotten** wanders at random. Any knock-through splatters it. 10 points.
- **Golden** wanders until it sees you, then holds that line. It survives a one-floor drop. 20 points.
- **Green** hunts you at ladders and floor crossings. It needs a three-floor drop. 40 points.

A chain smash is worth 5 extra points. Clearing a level is worth 20 and restores a life, up to five. Six designed levels come first. After that you can keep going on random boards.

| Key | Action |
| --- | --- |
| Arrows | Walk and climb |
| D | Dig |
| S | Smash |
| P | Restart, or retry after a death |
| Q | Quit |
| H or ? | Help |

## III. Architecture

`Main` loads one variant scene at a time. Keys **1**, **2**, and **3** switch among 2D Basic, 2D Physics, and 3D Basic.

2D Basic is a tile board plus a small set of actors:

- `CrabbyGameBoardBasic2D` owns the tiles, holes, and ladders.
- `ShovelerBasic2D` walks, climbs, digs, and smashes.
- `CrabbyBasic2D` is the apple. Rotten, golden, and green share that body and plug in a movement strategy: random, line-of-sight, or guided missile.
- `CrabbyApplesBasic2D` and the physics game spawn the round and report apple and Shoveler events.
- `CrabbyUI` draws the frame, help, Game Over, play-again, quit, and random-level dialogs. `CrabbyCamera` fits the board in the play area. `CrabbyRound` keeps score, lives, pause, retry, clear, and advancement. `CrabbySounds` plays the shared theme and effects.

Levels live in `levels/levels.tres`. Each round lists apple kinds, floors, columns, and facing. The `crabby_levels` editor plugin shows that list as a grid.
