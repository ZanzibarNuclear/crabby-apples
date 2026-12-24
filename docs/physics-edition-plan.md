# Physics Edition: Invariants First, Then Board, Then Physics Actors

Build 2D Physics as a new implementation that keeps Crabby Apples rules, interactions, and scoring. Start by writing those invariants to `docs/`, then place the board, then create physics-bodied players. Use 2D Basic as the baseline, not as a folder to copy.

## Intent

2D Basic is the **baseline**, not a folder to duplicate. Copying would keep working code, and it would also skip the chance to practice a cleaner physics architecture.

This edition optimizes for **learning and better technique**. Rebuild [`2d-physics`](../2d-physics) from the rules up. Leave [`2d-basic`](../2d-basic) untouched so the two versions can be compared.

Preserve:

- the rules of the game
- the effects of interactions
- the scoring system

Do not preserve pixel-stepped movement, `Area2D` actors, `_process` locomotion, or the current helper layout unless a piece still earns its place.

[`2d-physics/crabby-physics.tscn`](../2d-physics/crabby-physics.tscn) is only a placeholder, already loaded by key **2** in [`main.tscn`](../main.tscn).

## Build order

1. Save this plan to [`docs/physics-edition-plan.md`](physics-edition-plan.md).
2. Distill invariants from 2D Basic and write them to [`docs/physics-invariants.md`](physics-invariants.md).
3. Put the game board in place.
4. Create the key players as proper physics nodes.
5. Add force-driven movement, holes, and the round shell.
6. Play against the invariants.

```mermaid
flowchart TB
  Baseline[2D Basic baseline]
  PlanDoc[docs plan]
  Invariants[docs invariants]
  Board[Game board in place]
  Actors[Physics players]
  Forces[Forces gravity holes]
  Round[Rules shell and scoring]
  Play[Compare to invariants]

  Baseline --> PlanDoc
  PlanDoc --> Invariants
  Invariants --> Board
  Board --> Actors
  Actors --> Forces
  Forces --> Round
  Round --> Play
```

## Step 1. Distill game rules and mechanics

Create [`docs/crabby-apple-rules.md`](crabby-apple-rules.md). That file is the contract for how the game works. Regardless of how we implement the game, these boundaries define how the game is played and what players can expect.

Draft of what that document should contain, taken from 2D Basic:

### Board and space

- A 10x6 grid of 32x32 tiles.
  - Ten columns.
  - Six floors. Five diggable brick floors plus a solid ground floor. Ground floor is walkable and not diggable.
- Each cell is a 32x32 tile that is either a floor or ladder segment.
  - Floor segments can be solid (ground floor) or diggable (brick floors). Diggable segments can be partially dug or open holes.
  - Ladders join floors. All ladders have a bottom and a top. A ladders may have any one or more middle sections to make it span multiple floors.
- Digging a hole occurs in stages: floor → partial-1 → partial-2 → hole. Filling a hole follows those stages in reverse. Either may be interrupted by walking away.
- When a crabby apple is smashed through a hole, the hole fills up. When a crabby apple stands on a partial hole, it restores the floor. When a crabby apple escape from being stuck, it fills the hole in stages.

### Start, pause, lives, levels

- Levels are either defined or random.
  - Defined levels allow for the initial placement of the shoveler and any number and type of crabby apples.
  - A random level is generated as it starts.
- The game starts on level 1. Players start with 3 lives, one on the board and two in reserve (shown in the frame).
- The round starts when the Shoveler moves.
- The shoveler dies when an apple touches him. The exception is for apples that are stuck or falling.
- When the shoveler dies, the round ends. If there are still extra lives, one is used to replay the same level. If there are no more lives, the game is over.
- When all of the apples on a level are gone, the level is cleared. The player get an extra life, capped by some maximum number (e.g., 3). The player gets a moment to enjoy the achievement before moving to the next level.
- When all defined levels have been cleared, the player is offered a random level. If the player declines, the game is over. If the player accepts, the game starts on the new level and continues with random levels until all lives are lost, or possibly forever.
- There is no time limit.

### Player actions

- Use arrows to walk and climb. D to dig. S to smash.
- Walking speed on intact brick is the cruise pace. Partial holes slow the walk to two-thirds.
- Digging and smashing require standing on a floor, lining up beside the target brick, then one scoop per 0.6 s beat.
- Digging on a stuck apple in the current or facing cell hurries that apple's escape and does not scoop.
- Smashing on an escaping apple is ignored. Smashing on a stuck apple fills the brick; when the brick is whole, the apple is knocked through.
- Walking into the hole gap starts a fall down that column. Landing on a stuck or escaping apple smashes that apple and closes its hole. Landing on a live apple costs a life.
- Harmless apples (falling, stuck, escaping, stunned, dying) bump and reverse the Shoveler, or stop him if he is at that apple's hole. They do not kill him.
- Climbing snaps intent to a ladder. Left/right dismounts onto a nearby floor. Reaching the shaft end stops and faces front.
- Help (H), play (P), quit (Q), and continue actions raise a confirmation dialog.

### Apple behavior

- Apples walk floors and climb ladders at the Shoveler’s cruise pace. They choose a new direction at ladder centers, floor crossings, and board edges.
- Rotten: random legal choice. Any knock-through splatters. 10 points.
- Golden: wander until it sees the Shoveler on the same floor or ladder ahead, then hold that line. One-floor knock-through stuns for 1 s. Two or more floors splat. 20 points.
- Green: at start, face the Shoveler along the floor if they are not in the same column. At intersections, pick toward the Shoveler. One- or two-floor knock-through stuns. Three or more floors splat. 40 points.
- A hole is not a choice. The apple walks to the hole center, drops, and sticks 17 px below the floor line. One apple occupies a hole. A second apple that finds the hole taken turns around.
- Partial-1 or partial-2 stops the apple. It waits one scoop beat per remaining fill stage, filling as it waits, then continues.
- Stuck apples wriggle for 10 s, then climb out, filling the hole in three stages as they rise. After escape they pick left or right at random.
- Knock-through: the apple falls, fills holes it passes, and may chain onto a stuck apple below. Chain smash is +5. Floor count from the smash hole decides splat vs stun. A stunned apple that wakes on a hole falls; on a partial hole it fills.
- Apple–apple contact reverses both walkers and separates them. Climbing apples reverse on the shaft.

### Scoring

- Rotten splat 10, golden 20, green 40.
- Chain reaction earns 25 bonus points per apple-to-apple contact.
- Level clear +20.
- The score never goes down during a game.

### What is not an invariant

These are 2D Basic techniques, not rules:

- Writing `global_position` each frame
- Constant fall speed with no gravity
- Manual `Rect2` overlap as the only collision method
- `_process` as the movement loop
- `Area2D` as the actor body
- Exact pixel cruise of 20 px/s and fall of 40 px/s, except that walk, dirt walk, climb, and fall should stay readable and in the same relative order

The physics edition may change speeds slightly while tuning forces, as long as play still matches the rules above.

## Step 2. Put the game board in place

The painted board stays the same: same tiles, same shafts, same opening layout, same dig stages, same query language (`feet_cell`, `floor_line`, `is_hole`, `shaft_lines`, and so on).

What improves is the board as a **physics world**:

- New tile set (or a physics copy of the atlas) with a physics layer. [`2d-basic/crabby_tile_set.tres`](../2d-basic/crabby_tile_set.tres) currently has no collision shapes.
- Full floors, partial holes, ladder floors, and ground: solid standing surfaces.
- Open hole: two lip colliders matching the 7 px lips and 18 px gap.
- Board edges: `StaticBody2D` walls.
- Named 2D physics layers: floors, player, apples, ladders, sensors.
- Dig/fill/close must swap collision with the tile so a newly opened hole can be fallen through on the next physics tick.
- Keep tile queries for meaning. Collision answers occupancy. Tiles answer what the brick is.

The board scene can live in `2d-physics` with its own script and `class_name`. Reuse the spritesheet art. Reuse or re-author level _data_ so the six rounds and random template stay the same; do not silently keep 2D Basic scripts as the physics implementation.

## Step 3. Create the key players as physics nodes

Build new scenes. Do not convert copied `Area2D` actors in place.

**Shoveler** and **apples** (rotten, golden, green) become `RigidBody2D` nodes:

- Collision shapes sized like the current hitboxes (Shoveler 16×25, apple walk 18×12, stuck 18×34)
- Child `Area2D` or `contact_monitor` for touch, bump, and hole occupancy events
- `lock_rotation = true`, bounce 0, `can_sleep = false` while they must keep responding
- Gravity on by default

Godot’s physics intro: `CharacterBody2D` detects collision but does not simulate physics. `RigidBody2D` is moved by the engine after forces and gravity. Steer rigid bodies in `_integrate_forces()`. Use `_physics_process` for choice points, hole state, and other non-integration logic. Use `_process` only for visual work that is not physics.

```mermaid
flowchart TB
  Input[Input or apple AI]
  Forces["_integrate_forces: apply force"]
  Engine[Physics engine plus gravity]
  World[Floors holes ladders walls]
  Rules[Invariant rules and scoring]

  Input --> Forces
  Forces --> Engine
  World --> Engine
  Engine --> Rules
```

Tune so the game still plays like Crabby Apples: cruise near the old walk pace, dirt slower, falls accelerate under gravity, no spinning or bouncing.

Never write `position` every tick. Spawn and round reset may place a body once.

## What has to change after the actors exist

### Shoveler locomotion

- **Walk:** horizontal force toward cruise speed. Floor colliders replace `is_walkable(next)`.
- **Dirt:** lower target speed on partial holes.
- **Fall:** leave the floor; gravity drops the body. Hole entry is loss of floor over a gap, or the same gap test if that stays clearer.
- **Land:** floor or stuck-apple contact, then the landing pose and `landed` signal.
- **Walls:** static bodies, not a position push.

### Climbing

On a ladder, cancel gravity (ladder `Area2D` gravity override, or `gravity_scale = 0`), apply vertical force, and a light centering force toward ladder X. Dismount on the same floor-line rules as 2D Basic. Without this, gravity pulls climbers off the shaft.

### Apple walk, choice points, and bumps

- Apply force in `direction` while walking or climbing.
- At a ladder, floor crossing, or wall, stop thrust, run the same strategy `pick()`, then apply force the new way.
- Apple–apple contact reverses and separates. Prefer physics response over teleport nudges; use a short impulse only if bodies stick.
- Golden and green still decide from positions. They do not need a new AI, only a physics body to carry the chosen heading.

### Holes, stick, escape, knock-through

- Approach the hole center with force, then fall through the lip gap under gravity.
- Stick: freeze or hold at 17 px below the floor. A free rigid body will not sit in a hole by itself.
- Wriggle 10 s, then climb out with upward force while fill stages advance.
- Smash or chain: unfreeze, restore gravity, fall to a floor or another stuck apple.
- Death drop still fills passed holes. Splat vs stun still uses floor count, not impact speed.
- Shoveler pit drops use the same landing contacts.

### Dig and smash lineup

Walk with force to the stand point, then zero horizontal force while the 0.6 s scoop timer runs. Abort if the lineup path crosses a hole gap. Tile edits stay a rules action, not a movement hack.

### Round shell

Rebuild spawn, score, lives, pause, camera fit, UI, and audio against the invariants. Improve structure where it helps: rules code should not move bodies; bodies should not award points. UI, camera, and scoop timers do not belong in `_physics_process`.

Key 2 loads the real physics scene. Update [`README.md`](../README.md) so 2D Physics is the force-and-gravity edition.

## Improvement targets beyond the body swap

Use the rebuild to practice:

- Rules vs locomotion vs presentation as separate responsibilities
- Named collision layers instead of default layer 1
- Contact signals instead of per-frame rectangle scans where physics already knows the overlap
- Unique `class_name`s so both editions can load
- Spawn placement that does not overlap, using physics queries or the same feet/hitbox test
- Comments that explain the invariant, not the old pixel step

Share art, fonts, sounds, and the input map. Share level _content_. Do not share 2D Basic actor or movement scripts.

## Risks

- Rigid-body motion is not deterministic. Choice points and hole entry need tolerances so apples still turn at ladders.
- Soft forces feel mushy; stiff forces feel like the old stepper. Tune mass, force, friction, and gravity against the baseline paces.
- Hole lips, ladder gravity, and stuck freeze are the three places a naive rigid-body drop will break the rules.
- Direct `position` writes during play fight the solver.

## Out of scope

- Changing rules, interaction effects, scoring, or designed layouts
- Editing 2D Basic except as a reference
- 3D Basic
- Shipping a copied 2D Basic clone as the physics edition
