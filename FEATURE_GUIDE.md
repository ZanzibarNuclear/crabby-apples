# Crabby Apples feature guide

This guide records the game as it stands, then the planned golden and green apples. Golden and green spawn with their own pictures, splat points, and fall distance. Golden has a line-of-sight chase. Green has a first guided-missile chase. Near-miss cases for green still wait.

## The game now

Crabby Apples is a ladder-and-floor chase. The Shoveler digs holes, traps apples, and smashes them. A round is clear when every apple is gone. Level 1 has one rotten apple, one golden apple, and one green apple, so a mixed round is easy to try. Level 2 has 4 rotten apples. Level 3 has 7. After the designed rounds, the player can keep going on random boards. The score carries until a death. Restart returns to level 1 with a score of 0.

The board is 10 columns by 6 floors. Floor 0 is the ground floor. Columns run 0 to 9 from the left. Tiles are 32 by 32 pixels. Floors are brick, ladders, or the solid ground. Digging a brick goes floor, partial-1, partial-2, hole. The ground floor cannot be dug or smashed. A ladder shaft runs from a ladder top down through zero or more ladder middles to a ladder bottom.

The Shoveler walks at 20 pixels per second, climbs at that same pace, and falls at 40. A scooped floor slows the walk to two thirds. Dig is D. Smash is S. Arrows move and climb. P starts over, after a confirm during a live round. Help opens from the ? button. The round starts when the Shoveler takes a first move, left, right, up, or down. Apples wait until then. Each apple then follows its own movement strategy.

Dig and smash line him up on the tile beside the work, then swing the shovel. Each scoop is one 0.6 second beat. A hole has grass lips 7 pixels wide. The open gap is 18 pixels. He can stand on a lip. Walking into the gap starts a fall, unless a stuck apple is in that hole.

The Shoveler dies when his collision box meets a dangerous apple's body. The body box is the 18 by 12 pixel band of the apple, not the stem or the legs. Stuck, escaping, falling, dying, and stunned apples are harmless. If he falls onto a dangerous apple, that apple turns its mouth up and eats him. A stuck or escaping apple in the hole below him can catch the fall. Landing on it smashes it through. Digging beside a stuck apple lets that apple climb out at once.

His collision box is 16 by 25, centered, with the bottom 4 pixels above his feet. That keeps a smash stand beside a hole clear of a stuck apple.

## What every apple does today

Rotten, golden, and green apples can spawn. The level editor already offers all three kinds. Golden and green wear their own wriggle and splat frames, pay their own splat points, and need a longer knock-through fall before they die. Rotten still wanders with the random movement strategy. Golden wanders until it sees the Shoveler, then holds a straight chase. Green heads toward the Shoveler.

An apple waits on its start cell until the Shoveler moves. It walks and climbs at the Shoveler's pace, 20 pixels per second, and drops at 40. The node origin is the center of the feet. The sprite sits above that point. Walking uses a wriggle loop of two frames. Death uses a two-frame splat, then the apple is removed.

Rotten movement is random at choice points: the middle of a ladder, each floor of a climb, and the edge of the board. At a ladder it may keep walking, turn around, climb up, or climb down. At a floor on a climb it may keep climbing, turn around, or step off left or right. At a wall it turns around. A bump with another apple reverses its direction. Every kind bumps the same way.

A hole is not a choice. The apple walks to the hole's middle and drops. It stops 17 pixels below that hole's floor, wedged in the gap, and wriggles. After 10 seconds it climbs out, fills the hole in three stages as it rises, and walks off in a random left or right direction. While stuck, falling, or climbing out, it is harmless. A hole already holding a stuck, escaping, or falling apple turns the next apple around.

Partial-1 and partial-2 stop an apple. It fills one scoop per shovel beat, then keeps the same direction. If the brick opens into a hole while it is filling, it drops in.

Smash is the kill. Three smashes fill the hole. On the third, a stuck apple is knocked through. It falls until a solid floor or a stuck apple below. A smashed apple falls through open holes on the way down. Landing on a stuck apple knocks that apple through too. Each apple-to-apple hit adds 5 chain points, whatever kinds are involved. A splat pays by kind: rotten 10, golden 20, green 40. Clearing the round adds 20. Holes the dying apple has already passed close behind it.

A rotten apple splats after that knock-through fall, including a fall of one floor. A golden apple splats only after a fall of two or more floors. A green apple splats only after a fall of three or more floors. A golden or green apple that survives is stunned for about 1 second, harmless, then fills a partial hole or walks on brick or the ground floor.

## How the kinds share code

One shared Crabby body holds walking, climbing, holes, filling, smash, chain, and bumps. Each kind is an inherited scene with its own pictures and script. Movement is a strategy the apple adopts. Rotten uses the random strategy. Golden uses the line-of-sight strategy. Green uses the guided-missile strategy. Kind scripts hold splat points and the fall distance needed to die. Spawn picks the scene from the level's apple kind.

The logic that differs stays in those kind scripts and movement strategies. Shared apple life stays on the Crabby body.

## Art for the three kinds

Each kind has four 32 by 32 pictures in `art/apple-panic`:

- frames 1 and 2: the wriggle loop
- frames 3 and 4: the splat

Rotten uses `rotten-apple1.png` through `rotten-apple4.png`. Golden uses `golden-apple1.png` through `golden-apple4.png`. Green uses `green-apple1.png` through `green-apple4.png`. The animations stay the same: wriggle loops, splat plays once.

The golden and green bodies match the rotten silhouette: stem, round body, legs. The lethal body band can stay the same 18 by 12 rectangle unless a later measurement shows otherwise.

## How the three kinds differ

| | Rotten | Golden | Green |
| --- | --- | --- | --- |
| Fall needed to splat | The knock-through fall, even one floor | At least 2 floors | At least 3 floors |
| Short fall | Splats | Stunned about 1 second, then walks or fills | Stunned about 1 second, then seeks the Shoveler |
| Splat points | 10 | 20 | 40 |
| Movement strategy | Random at every ladder, floor, and wall | Random until the Shoveler is in line of sight, then a straight chase | Guided missile toward the Shoveler |
| Line of sight | Unused | Horizontal or vertical | Unused; distance does not matter |

A splat pays by the kind of apple that dies: rotten 10, golden 20, green 40. Clearing the round still adds 20.

### Rotten apple

Rotten is the apple in the game now. It wanders by random choice. A knock-through fall ends in a splat on the next landing, whether that landing is one floor down or several. It does not hunt the Shoveler.

### Golden apple

Golden is tougher. A knock-through fall of one floor does not splat it. A fall of two or more floors splats it.

A surviving golden apple never lands in a hole. It passes through an open hole and keeps falling. On a partial hole it fills the brick the usual way. On brick or the ground floor it walks. After the landing it is stunned for about 1 second. During that stun it is harmless, which gives the Shoveler extra time to escape. Then it turns dangerous and resumes its own movement strategy.

Golden uses the random walk until it sees the Shoveler. Sight is horizontal or vertical. If golden and the Shoveler are on the same floor and golden is walking toward him, golden sees him, even when other apples, ladders, holes, or other tiles sit between them. The same idea applies on a ladder: if golden is climbing and the Shoveler is ahead on that same ladder, golden sees him. Once golden has that sight, it heads straight to the Shoveler and stops rolling a new choice at every ladder and every floor crossing. Sight ends when the Shoveler leaves that floor, or leaves that ladder for the next column. Golden then returns to the random walk until it spots him again.

At a ladder or a floor crossing, golden can also look the other way. Walking past a ladder, golden looks up and down. If the Shoveler is standing on that ladder, golden climbs toward him. Climbing past a floor, golden looks left and right. If the Shoveler is standing on that floor, golden steps off toward him. Finer sight cases wait until later, one scenario at a time.

A bump treats golden the same way it treats every other apple: the apple turns around. That turn disrupts golden's smarter strategy for a moment, so golden loses ground. After that moment, golden resumes its own strategy. The delay will be chosen during implementation. The bump does not change walking speed.

### Green apple

Green is the toughest. A knock-through fall of one or two floors does not splat it. A fall of three or more floors splats it.

A surviving green apple follows the same landing rule as golden: it passes through an open hole, fills a partial hole, or walks on brick or the ground floor. It is stunned for about 1 second, harmless during that stun, then turns dangerous and resumes its own movement strategy.

Green uses a guided-missile strategy. The first walk is along the floor toward the Shoveler. If green starts directly above or below him, green keeps its own facing and walks to a ladder. After that, green keeps its heading until a ladder or a floor crossing. At that intersection it chooses a direction toward the Shoveler, then sticks with that until the next intersection. If the Shoveler is above and to the left, green walks left or climbs up. When a ladder offers both of those closing moves, a coin toss picks one. If green passes under or over the Shoveler, it continues to the next ladder and then climbs toward his floor. When green reaches the Shoveler's floor, it steps off and walks toward him, even if they are on the same column. A ladder that only leads away from his floor, such as the top of a shaft when he is above, is ignored, and green keeps walking.

A bump treats green the same way it treats every other apple: the apple turns around. That turn disrupts green's pursuit for a moment, so green loses ground. After that moment, green resumes its own strategy. The delay will be chosen during implementation. The bump does not change walking speed.

After a stun or a climb out of a hole, golden and green resume their own movement strategies.

## Chain reactions

A chain does not care which kinds of apples are involved. Each hit from one apple to the next adds 5 bonus points.

Survival and the chain are independent rules. How far each apple falls before it hits the next apple or a solid floor decides whether that apple splats. The fall distance needed to die stays with that apple's kind. Hitting a stuck apple ends the falling apple's drop at that apple's floor and knocks that stuck apple through, whatever the fall distance was. The apple that was hit then starts its own fall, and its own fall distance decides whether it splats.

Example: three holes lined up. A golden apple is stuck in the top hole, and a green apple is stuck in the bottom hole. Smash the golden apple. It falls 2 floors and hits the green apple, so the golden apple splats and the hit adds 5 chain points. The green apple is knocked through and falls 1 floor. That drop is short of the 3 floors green needs, so the green apple survives, stays stunned for about 1 second, and later seeks the Shoveler.

If that golden apple had fallen only 1 floor before hitting the green apple, the golden apple would survive, take the short-fall steps, and carry on. The green apple would still be knocked through.

## Shared rules for every kind

All three kinds fall into open holes and get stuck. A knock-through fall passes through an open hole, whatever the kind. A rotten apple splats on the landing. A golden or green apple splats only when that apple's fall was long enough. A survivor is stunned for about 1 second, then fills a partial hole or walks on brick or the ground floor.

Every kind bumps the same way. A bump turns the apple around.

## Left for later

Level 1 is the mixed test round. Later designed rounds can stay as they are while golden and green take shape.

Help, an about page, and a backing story wait for a later polishing pass. The first job is to get golden and green working.

Golden and green spawn with their pictures and splat rules. Golden has the line-of-sight chase. Green has the guided-missile chase, including the pass under or over the Shoveler.

## Suggested build order

1. Spawn golden and green with their own wriggle and splat frames.
2. Give each kind its fall distance, short-fall survival, 1 second stun, and return to danger.
3. Add golden line-of-sight chase and green pursuit, trying the detailed cases as they appear. Golden holds course while the Shoveler stays on that floor or ladder, and can turn at a crossing when it spots him the other way. Green heads toward the Shoveler, with a coin toss when both a floor and a ladder would close the gap.
4. Play smash, short falls, mixed chains, scoring, bumps, and a restart.
5. Polish help and later levels when the three kinds play well.
