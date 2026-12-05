## John
- Player and enemy visuals need completed
- Fighting enemies is not super fun/engaging
- All enemies bulk up and share hitboxes making a giant enemy health blob thats easy to avoid but super healthy
- No way to gain health I do not think, the health upgrades do not feel good
- No sounds, needs music and sfx
- No pause or leave level

## Trent 
- Visuals do not fit a theme
- No sounds
- No end
- No score (No Goal?)
- No pause menu/way to close once game started
- Should add a dash
- Should add a boss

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