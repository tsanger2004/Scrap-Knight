# Scrap Knight Postmortem

## Project summary

Scrap Knight is a top-down survival shooter where the player collects Fuel,
Cog, and Scrap parts to change how they fight through waves of enemies. At
first, I wanted to make a bigger roguelite with a final boss, but I had to
reduce the scope. I focused on one arena, three enemy types, replaceable parts,
and surviving until the player is defeated. Finishing the survival mode was a
big accomplishment, but making the game fun was still a challenge.

## What went well

### 1. Audio and sound effects

Audio became one of my favorite parts of the game. The music and sounds for
gunfire, metal impacts, and enemy dashes help make combat easier to understand
and fit the scrapyard setting. I also added some pitch variation so repeated
sounds would not feel exactly the same. I liked being able to add a sound and
quickly hear whether it matched the action.

### 2. Enemy separation

I added separation steering and overlap resolution to stop enemies from
clumping together. Enemies still move toward the player, but they try to keep
some space from each other as they move. The overlap resolution handles
enemies that still end up too close. This made groups easier to read without
needing to add a navigation graph.

### 3. Part rarity

Common, Rare, and Epic parts have different strengths and appearances. Fuel,
Cog, and Scrap each do something different, so picking one up can change how
the player fights without needing an upgrade screen. The rarities also make
some drops feel more exciting, while keeping the number of part types
manageable.

### 4. Gunner strafing

The Gunner strafes around the player instead of only chasing them. This makes
the enemies move in different ways and gives the player more to pay attention
to while aiming. I enjoyed tuning how the dodge feels. I wanted it to be useful
without making it too frustrating or too difficult to deal with.

## What did not go as well

### 1. Finding a satisfying gameplay loop

I had trouble making combat fun to repeat without making the project much
bigger. I kept the parts and random drops, but did not add things like
meta-progression or multiple arenas. Keeping the scope smaller helped me
finish a playable survival game, but the fighting, collecting, and upgrading
could still use more work. Next time, I would test the basic gameplay earlier
and decide on a clear goal for each run before adding more systems.

### 2. Artwork and time management

I did not leave myself enough time to work on the artwork as much as I wanted.
The player, enemies, weapons, and environment needed to look more consistent
as part of the same western scrap-robot world. I should have planned the art
earlier, made a list of the sprites I needed, and left time to check how they
looked in the game as well as given the player and each enemy proper animations.

### 3. UI visuals

The menus and HUD work, but they do not look as polished as I wanted. I could
have spent more time improving their layout and making their visual style fit
the rest of the game. Next time, I would decide on the visual style earlier
and leave more time to polish the menus and HUD.

## Techniques and patterns

### Finite-state machines for enemy behavior

Enemies use states such as Chase, Attack, Recover, and Strafe. Chargers also
have flash, telegraph, and dash states. Using states made it easier to see how
enemies change behavior, and let the enemy types share an update loop while
still acting differently. I found this easier to tune than putting all the
behavior in one large group of conditions.

### Data-driven tuning

Gameplay values in `data/game.cfg` load when the game starts. This lets me
adjust things like spawn intervals, enemy speed, and damage without
recompiling. I used this because I changed balance values a lot, and keeping
them separate from the behavior code made it easier to try different settings.

### Separation steering and overlap resolution

Enemies move toward the player while trying to keep space from each other. An
overlap-resolution pass pushes them apart if they still get too close. I added
this after early feedback said enemies were clumping into a hard-to-read
group. The steering spreads them out as they move, and the overlap resolution
helps with any remaining overlaps without needing a navigation graph.

## Playtesting and tuning

John and Trent gave feedback about unclear visuals, missing audio and pause
controls, and the combat loop not being engaging enough. John also said the
enemies grouped together and that health upgrades did not feel very useful.
Their feedback helped me decide what to work on next, including enemy spacing,
part effects, the score and pause features, and audio.

The tuning changes I made included:

| Value | Before | After | Why I changed it |
|---|---:|---:|---|
| `spawn_interval` | 1.20 s | 1.45 s | Give the player more time at the start |
| `spawn_interval_wave_reduction` | 0.08 s/wave | 0.07 s/wave | Make difficulty increase more gradually |
| `spawn_interval_floor` | 0.28 s | 0.52 s | Keep late-game enemy numbers more manageable |
| `enemy_speed` | 100 | 82 | Give the player more time to react |
| `enemy_speed_wave_bonus` | 3/wave | 2/wave | Make enemies speed up more slowly |

After the playtest, I added some things based on their feedback. I added a
tutorial, enemy steering and separation, and a leaderboard to give the player
a goal. I also made more tuning changes to some of the core systems and
finished the art and audio.

## Known bugs

I do not know of any bugs that I can consistently reproduce, but that does not
mean the game is bug-free.

## AI Disclosure

- GitHub Copilot, accessed through Copilot SDK in VS Code, helped with the
  project structure, Odin/Raylib setup, and CP2 architecture. It also helped
  implement the tutorial, made a temporary screenshot system that I removed,
  helped split a few large files into multiple files, and helped create the
  enemy separation system and its overlap resolution.
- I reviewed and understood the submitted code and made the final decisions
  about the code and design changes.
