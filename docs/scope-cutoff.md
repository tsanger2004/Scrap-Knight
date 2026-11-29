# Scrap Knight - Feature Freeze

## Cutoff

The scope cutoff is the game as it currently exists: a complete, playable
single-arena survival-shooter prototype. The features listed below are in
scope for this project. New features beyond this list are deferred; they are
not required to call the current game complete.

This document supersedes the earlier CP2 scope cutoff in [the game design
document](gdd.md), which was written before the current menus, tutorial,
enemy behaviors, and progression systems were added.

## Included in the game

### Run and arena

- One top-down scrapyard arena, loaded from the LDtk level.
- A main menu with Play, Tutorial, Settings, Leaderboard, and Exit options.
- A survival run that starts at wave 1 and becomes more demanding over time.
- Game Over when the player's health reaches zero, with a key press to start a
  new run.
- A pause menu with Resume and Main Menu options.
- A HUD showing the player's status, active parts, wave, kills, and score.

### Player and combat

- WASD or arrow-key movement, mouse aiming, and mouse-button firing.
- Player health, temporary damage invulnerability, and part-based shield.
- Three enemy types:
  - **Scrapper:** pursues and attacks at close range.
  - **Charger:** telegraphs and dashes toward the player.
  - **Gunner:** fires projectiles, keeps distance, and can strafe away from
    incoming shots.
- Enemy separation and overlap resolution to keep groups from stacking into
  one large hitbox.
- Increasing enemy pressure through wave-based spawn rates, speed, and health.
- Score and kill tracking, including a local top-five leaderboard saved
  between runs.

### Drops and player builds

- Enemies can drop Fuel, Cog, or Scrap parts.
- Each part system has two possible effects, and collecting a part replaces
  the active effect in that system:
  - **Fuel:** Flame or Turbo.
  - **Cog:** Heavy or Spread.
  - **Scrap:** Glass or Tank, changing health, movement speed, and shield.
- Fuel, Cog, and Scrap effects can be active together.
- Common, Rare, and Epic drop rarities affect their presentation and
  effectiveness.
- Runtime balance values and drop settings are loaded from `data/game.cfg`.

### Menus, tutorial, and settings

- An interactive tutorial covering movement, aiming, combat, and collecting
  each part type.
- Settings for master volume and fullscreen mode.
- A local leaderboard displaying run scores, waves, and kills.
- Escape pauses an active run; the pause menu can resume or return to the
  main menu.

## Explicitly outside this cutoff

The following are not part of the current required game scope:

- A final boss or boss encounter.
- Additional arenas, levels, campaigns, or an ending beyond the survival run.
- A player dash ability.
- More enemy types, weapon-part systems, or part effects than those listed
  above.
- Arena hazards, meta-progression, or persistent unlocks.
- A full music and sound-effects set. The current build has a pickup sound;
  additional audio is not required for this cutoff.

These items may be considered later, but should not be added as requirements
for completing the current scope.
