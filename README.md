# Scrap Knight - Main Quest Project

**Student Name:** Nolan Tsang

**Class:** CSCI 4160U Game Development

**Repository Link:** https://github.com/tsanger2004/Scrap-Knight

---

## Description

**Description:**
Scrap Knight is a top-down action roguelite game where the player's weapon is built from scavenged mechanical parts. Players must constantly fight, collect new effects, and adapt their weapon to survive increasingly difficult enemies.
The player's weapon sprite rotates toward the mouse, with its handle anchored near the player.

---

## Platform & Tools

* PC
* Raylib
* Odin
* Git/GitHub

---

## How to build and run the game

The prototype uses Odin's built-in `vendor:raylib` package. With Odin installed and
available on `PATH`, run:

```powershell
odin run src
```

To build an executable without launching it:

```powershell
odin build src -out:scrap_knight.exe
.\scrap_knight.exe
```

## Source layout

The Odin source files are in `src/` and are part of the same `main` package:

* `main.odin` - player controls, core game flow, and the application loop.
* `enemies.odin` - enemy spawning, combat behavior, movement, and hostile projectiles.
* `parts.odin` - part drops, rarity, pickup collection, and player effect application.
* `leaderboard.odin` - local score ranking, run recording, and file persistence.
* `menu.odin` - menu state, screens, settings, and decorative menu characters.
* `tutorial.odin` - tutorial state, lesson progression, and tutorial rendering.
* `render.odin` - shared coordinate/cursor helpers and gameplay rendering.
* `types.odin` - shared constants, enums, and data structures.
* `assets.odin` - configuration, level, and asset loading and cleanup.

## Prototype controls

* **WASD / Arrow keys** - Move the Scrap Knight.
* **Mouse** - Aim.
* **Left mouse button** - Fire the assembled weapon.
* **Escape** - Pause/resume during gameplay.
* **R** - Rebuild after the player is defeated.
* **Escape** - Return to the main menu from the death screen.

## Combat feedback

Taking damage briefly flashes the arena red and shakes the playfield. Standard
shots have a short yellow trail; Flame rounds use a brighter orange glow and
longer fiery trail, and set enemies ablaze until they die, dealing one damage
every 1.5 seconds. These effects are drawn with Raylib primitives and need no
additional visual assets. Enemies flash fully red for half a second when hit;
the player and enemies also use a varied-pitch metal impact sound that cues
projectile hits about 0.1 seconds before impact.
All three enemies have larger player-bullet
hit ranges to make their wide sprites easier to hit. Gunner projectiles originate
from the left-side gun on its sprite; the Gunner swoosh cues its dash 0.5 seconds
ahead using `assets/swoosh.mp3`, and
Charger dashes use `assets/charger.wav`. `assets/Nolan's Game-Menu Music.mp3`
loops continuously through menus and gameplay. Player and enemy shots use
`assets/gunshotsfx.wav`.

## Score and local leaderboard

Enemy kills award points: 100 for Scrappers, 150 for Gunners, and 250 for
Chargers, plus 10 points per current wave. Your score appears in the HUD and
game-over screen. The main menu's local leaderboard keeps the top five runs,
including each run's wave and kills, in `data/leaderboard.txt`.

## Design slice

This first playable slice focuses on the project's core loop:

1. Fight increasingly dense waves of Scrappers, Chargers, and Gunners.
2. Collect Fuel, Cog, and Scrap drops that replace the active effect in each system.
3. Survive as long as possible while adapting to changing weapon effects.

## CP4 enemy behavior

Enemies use an explicit state machine with combat and movement states:

* **Chase** - steer directly toward the player's current position.
* **Attack** - when contact range is reached, apply the existing enemy damage system once.
* **Recover** - pause for a short wind-up/cooldown, then return to **Attack** if still in range or **Chase** if the player escaped.
* **Strafe** - Gunners dodge away from the nearest approaching player bullet between shots, then return to ranged attacking. They only dodge at range and respect a cooldown; up close, they retreat steadily instead.
* **Charge Flash / Charge Telegraph / Charge Dash** - Chargers flash, show a directional warning, then dash along the locked direction.

The transitions are `Chase -> Attack` on contact, `Attack -> Recover` after the hit,
`Attack -> Chase` if the player leaves range, and `Recover -> Attack/Chase` when
the cooldown ends. Gunners can enter `Strafe` only between shots, when an incoming
player bullet is close, they are outside their close-range zone, and their dodge
cooldown has expired. Their dodge direction stays fixed for the full strafe, and
they retreat steadily instead of dodging when the player gets too close. Chargers
begin their telegraphed dash when the player is within their configured charge range.
Enemies steer toward the player's current
position while using separation steering to move around nearby enemies. A final
overlap-resolution pass keeps their hitboxes from stacking. This fits the open,
bounded arena without requiring a navigation graph. Scrappers use contact attacks;
Chargers dash into contact, and Gunners keep distance and fire hostile projectiles while their
type-specific speed, health, and damage tuning preserves their different combat roles.

Runtime tuning is read once from `data/game.cfg` at startup. Edit a value such as
`player_speed` or `spawn_interval`, restart the game, and the behavior changes
without editing Odin code. The LDtk level in `data/main_arena.ldtk` supplies the
arena tile layout and player spawn. Its tileset, player texture, and pickup sound
are loaded once at startup and shared by the game loop.

---

## CP5 balancing

The tuned difficulty curve is **forgiving opening -> rising mid-run pressure ->
controlled late-run ceiling**. The run gives the player time to learn the weapon
and enemy telegraphs, then density and enemy speed become more demanding. The
spawn floor prevents the late game from becoming an unreadable instant spike.

### Before and after

| Tuned value | Before | After | Purpose |
|---|---:|---:|---|
| `spawn_interval` | 1.20 s | 1.45 s | Longer breathing room in the opening |
| `spawn_interval_wave_reduction` | 0.08 s/wave | 0.07 s/wave | Slower, more gradual mid-run ramp |
| `spawn_interval_floor` | 0.28 s | 0.52 s | Keeps late-run enemy density readable |
| `enemy_speed` | 100 | 82 | Gives players more reaction time early |
| `enemy_speed_wave_bonus` | 3/wave | 2/wave | Slows the speed escalation |
| `enemy_health_wave_bonus` | +1 health/3 waves | +1 health/4 waves | Delays the health step-up |
| `charger_damage`  | 14 | 20 | Increased Threat |
| `scrapper_damage` | 8 | 14 | Increased Threat |
| `gunner_damage` | 10 | 15 | Increased Threat |

### Enemy drop systems

Defeated enemies now drop one of three independent systems. Each pickup replaces
only that system's current variant; Fuel, Cog, and Scrap effects can coexist.

* **Fuel can**
  * **Flame:** slower projectiles with bonus damage; 8 base shots.
  * **Turbo:** 45% shorter firing interval; 10 base shots to offset its faster firing.
* **Cog**
  * **Heavy:** adds bonus damage to every shot; 8 base shots.
  * **Trident:** fires a center shot and two angled side shots; 6 base firing bursts.
* **Scrap**
  * **Glass:** 30 less maximum health and 45 movement speed gained, with no shield.
  * **Tank:** 30 more maximum health, 35 movement speed lost, and a one-hit shield
    that recharges after 8 seconds.
  * Every Scrap pickup restores 5 health, up to the current maximum.

All variants and numerical tradeoffs are loaded from `data/game.cfg`, so edits
can be tested at the next restart without recompiling.
Fuel and Cog durability is spent once per firing trigger. Their remaining shots
are shown as separate HUD bars; collecting a replacement resets that system's
capacity. Rare and Epic pickups increase capacity by rarity, capped between 5
and 15 shots. Adjust each variant's base shot capacity in `data/game.cfg`.

### Item rarity

Every Fuel, Cog, or Scrap drop rolls as **Common**, **Rare**, or **Epic**.
The rarity controls both presentation and effectiveness:

* **Common:** silver-white floor glow and base values.
* **Rare:** blue floor glow, 25% stronger tradeoff or bonus.
* **Epic:** purple floor glow, 50% stronger tradeoff or bonus, with a wider
  Cog spread pattern.

Rare drop odds are configurable with `rarity_rare_chance` and
`rarity_epic_chance` in `data/game.cfg`. Epic is checked first, so the
remaining probability becomes Common; the three tiers are visually distinct
while standing on the ground.

### Evidence behind the tune

The shape was measured directly from the existing formulas:

* Spawn interval is `max(spawn_interval - wave * spawn_interval_wave_reduction,
  spawn_interval_floor)`. At wave 1 this changes from 1.12 s to 1.38 s, making
  the opening interval about 23% longer.
* At wave 10 the interval changes from 0.40 s to 0.75 s, while wave 15 changes
  from 0.28 s to 0.52 s. The former reached 0.28 s at wave 12; the tuned curve
  reaches 0.52 s at wave 14 and remains there. This adds a clearly readable
  pressure transition instead of a fast floor.
* Enemy speed is `enemy_speed + wave * enemy_speed_wave_bonus`. At wave 5 speed
  changes from 115 to 92, and at wave 10 from 130 to 102. Health is `base +
  wave / health_wave_bonus`; the +1 health threshold moves from wave 3 to wave
  4 and from wave 6 to wave 8.

To retune CP5, change only `data/game.cfg` and restart. No recompilation is
needed. These values are loaded at startup through `load_tuning()` in
`src/assets.odin`; no balance constant in CP5 should be duplicated into Odin.
