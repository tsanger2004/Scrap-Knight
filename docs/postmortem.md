# Scrap Knight Postmortem

## Project summary

Scrap Knight is a top-down survival shooter where players collect Fuel, Cog,
and Scrap parts to change how they fight through escalating waves. The original
design imagined a larger roguelite with a final boss. I narrowed the scope to
one arena, three enemy types, replaceable part effects, and a survival run that
ends when the player is defeated. Finishing that loop was an achievement, but
making it engaging remained a central design challenge.

## What went well

### 1. Audio and sound effects

Audio became one of the parts of the game I am happiest with. Looping music and
distinct sounds for gunfire, metal impacts, and enemy dashes make combat easier
to read and support the scrapyard setting. Slight pitch variation helps
repeated effects feel less identical. I could add these sounds in focused steps
and immediately hear whether each matched its action.

### 2. Arena layout and LDtk

LDtk let me build the arena visually instead of encoding its tiles by hand.
The game loads the level data and player spawn at startup, keeping layout work
separate from combat code. The arena provides space for movement, aiming,
enemy routes, and dropped parts. I can revise it without rewriting the game
loop.

### 3. Part rarity

Common, Rare, and Epic drops vary in effectiveness and presentation. Fuel,
Cog, and Scrap each have distinct effects, so a pickup changes the build
without requiring an upgrade screen. Rarity makes drops feel more valuable
while keeping the number of part types manageable. That fits the theme of
adapting equipment from whatever the player finds.

## What did not go as well

### 1. Finding a satisfying gameplay loop

I had trouble making repeated combat feel fun without expanding the project
into a much larger roguelike. I kept parts and random drops, but avoided adding
meta-progression or multiple arenas. Narrowing scope helped me finish a
playable survival game, though fighting, collecting, and adapting still need
more iteration. Next time, I would test the basic loop earlier and define a
clear run goal before adding more systems.

### 2. Artwork and time management

I did not leave enough time to revise the artwork to the standard I wanted.
The player, enemies, weapons, and environment needed more consistency as one
western scrap-robot world. I should have planned the art earlier, blocked out
required sprites first, and reserved time to test them at in-game size.

### 3. UI polish

The menus and HUD work, but are not as polished as I wanted. I added a
tutorial, settings, pause menu, and leaderboard without leaving enough time
for layout and usability testing. I would set a visual hierarchy earlier and
ask someone to use the menus without instructions, noting where they hesitate
or miss information.

## Techniques and patterns

### Finite-state machines for enemy behavior

Enemy behavior uses named states such as Chase, Attack, Recover, and Strafe;
Chargers also have flash, telegraph, and dash states. The state machine makes
transitions explicit and lets enemy types share an update loop while keeping
different combat behavior. It is easier to tune than one large block of
nested conditions.

### Data-driven tuning

Gameplay values in `data/game.cfg` are loaded at startup, so I can adjust spawn
intervals, enemy speed, and damage without recompiling. I used this approach
because balance changes happen often, and separating values from behavior code
makes comparisons and iteration easier.

### Separation steering and overlap resolution

Enemies steer toward the player while adding separation when close to one
another; an overlap-resolution pass pushes them apart again. I used this after
early feedback described a hard-to-read enemy clump. Steering spreads enemies
while they move, and overlap resolution handles remaining overlaps without
requiring a navigation graph.

## Playtesting and tuning

John and Trent's notes identified problems beyond enemy behavior: unclear
visuals, missing audio and pause controls, and an unengaging combat loop. John
also reported enemies bunching into a health-heavy group and health upgrades
feeling weak. This feedback helped prioritize enemy spacing, part effects,
score and pause features, and audio.

The documented tuning record includes these before-and-after values:

| Value | Before | After | Intended effect |
|---|---:|---:|---|
| `spawn_interval` | 1.20 s | 1.45 s | Give the opening more breathing room |
| `spawn_interval_wave_reduction` | 0.08 s/wave | 0.07 s/wave | Make pressure rise more gradually |
| `spawn_interval_floor` | 0.28 s | 0.52 s | Keep late-game enemy density readable |
| `enemy_speed` | 100 | 82 | Give the player more reaction time |
| `enemy_speed_wave_bonus` | 3/wave | 2/wave | Slow the speed increase over a run |

These are documented adjustments, not results from a controlled test. The
design notes calculate an opening interval change from about 1.12 to 1.38
seconds and a late-game floor change from 0.28 to 0.52 seconds. There is no
recorded follow-up test proving the game is balanced. Next, I would record
survival time, wave reached, and part choices, and ask when pressure becomes
too high.

## Known bugs

I have no known reproducible bugs to report. That does not guarantee the game
is bug-free; it should still be tested on another machine and through a full
run before release.

## AI Disclosure

- GitHub Copilot, accessed through Copilot SDK in VS Code, assisted with project
  structure, Odin/Raylib setup, CP2 architecture, helped implement tutorial, created a temporary system to take screenshots (removed), helped refactor code out of 1 giant main file into many files, created the seperation system enemies use to not cluster together as well as the associated overlap issue.
- The author reviewed, understood, and made the final decisions for all submitted
  code and design changes.