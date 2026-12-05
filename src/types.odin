package main

import rl "vendor:raylib"

// Shared constants and data structures used by loading, simulation, and rendering.
// Window and arena dimensions are shared by gameplay bounds and rendering.
SCREEN_W :: 1280
SCREEN_H :: 720
ARENA_W :: 960
ARENA_H :: 720
SIDEBAR_X :: ARENA_W
// Destination sizes used by draw_player_sprite and draw_enemy_sprite; half-sizes also set arena margins.
PLAYER_RENDER_SIZE :: 64
PLAYER_RENDER_HALF_SIZE :: PLAYER_RENDER_SIZE / 2
CHARGER_RENDER_SIZE :: 64
CHARGER_RENDER_HALF_SIZE :: CHARGER_RENDER_SIZE / 2
SCRAPPER_RENDER_SIZE :: 64
SCRAPPER_RENDER_HALF_SIZE :: SCRAPPER_RENDER_SIZE / 2
GUNNER_RENDER_SIZE :: 64
GUNNER_RENDER_HALF_SIZE :: GUNNER_RENDER_SIZE / 2

MAX_ENEMIES :: 48
MAX_BULLETS :: 96
MAX_ENEMY_BULLETS :: 64
MAX_PARTS :: 24
MAX_LEVEL_TILES :: 3000
MAX_LEADERBOARD_ENTRIES :: 5

// Vec2 aliases Raylib's floating-point 2D position type.
Vec2 :: rl.Vector2

// Enemy_Kind selects the enemy's combat tuning.
Enemy_Kind :: enum { Scrapper, Charger, Gunner }
// Enemy_State is the per-enemy state-machine state.
Enemy_State :: enum { Chase, Attack, Recover, Strafe, Charge_Flash, Charge_Telegraph, Charge_Dash }
// Part_Kind identifies the independently replaceable drop system.
Part_Kind :: enum { Fuel, Cog, Scrap }
// Rarity scales a drop's effectiveness and presentation.
Part_Rarity :: enum { Common, Rare, Epic }
// Each part system selects one of its available effects.
Fuel_Effect :: enum { None, Flame, Turbo }
Cog_Effect :: enum { None, Heavy, Spread }
Scrap_Effect :: enum { None, Glass, Tank }
// Game_State controls whether simulation is active or awaiting a restart.
Game_State :: enum { Playing, Game_Over }

// Menu_State controls the main menu and its secondary screens.
Menu_State :: enum { Main, Tutorial, Settings, Playing, Paused, Leaderboard }

// Tutorial_Step is the ordered, interactive tutorial state machine.
Tutorial_Step :: enum {
	Movement,
	Mouse_One,
	Mouse_Two,
	Mouse_Three,
	Approach_Enemy,
	Shoot_Enemy,
	Collect_Scrap,
	Explain_Scrap,
	Collect_Fuel,
	Explain_Fuel,
	Collect_Cog,
	Explain_Cog,
	Defeat_Enemies,
	Complete,
}

// Menu_Preview tracks decorative enemies that wander behind menu screens.
Menu_Preview :: struct {
	pos: Vec2,
	direction: Vec2,
	change_timer: f32,
	kind: Enemy_Kind,
	alive: bool,
}

// One saved run's score and the wave/kills reached when it ended.
Leaderboard_Entry :: struct {
	score: int,
	wave: int,
	kills: int,
}

// Fixed-capacity, highest-score-first local leaderboard.
Leaderboard :: struct {
	entries: [MAX_LEADERBOARD_ENTRIES]Leaderboard_Entry,
	count: int,
}

// Player contains movement, health, and weapon timing state.
Player :: struct {
	pos: Vec2,
	health: f32,
	max_health: f32,
	shield_ready: bool,
	shield_recharge_timer: f32,
	speed: f32,
	fire_timer: f32,
	invulnerable: f32,
}

// Enemy stores steering data and the timers used by its state machine.
Enemy :: struct {
	pos: Vec2,
	kind: Enemy_Kind,
	state: Enemy_State,
	// Shared phase timer; ability directions stay locked until their action completes.
	state_timer: f32,
	charge_direction: Vec2,
	strafe_direction: Vec2,
	strafe_cooldown_timer: f32,
	// Prevents the same predicted dodge sound from playing twice.
	gunner_dash_sound_played: bool,
	health: int,
	burning: bool,
	burning_tick_timer: f32,
	damage_flash_timer: f32,
	speed: f32,
	alive: bool,
}

// Player projectile; its sound latch prevents duplicate pre-impact cues.
Bullet :: struct {
	pos, velocity: Vec2,
	damage: int,
	flame: bool,
	hit_sound_played: bool,
	alive: bool,
}

// Hostile Gunner projectile; its sound latch prevents duplicate pre-impact cues.
Enemy_Bullet :: struct {
	pos, velocity: Vec2,
	damage: int,
	hit_sound_played: bool,
	alive: bool,
}

// Part is a collectible upgrade dropped by defeated enemies.
Part :: struct {
	pos: Vec2,
	kind: Part_Kind,
	rarity: Part_Rarity,
	alive: bool,
}

// Game is the complete mutable state for one run.
Game :: struct {
	player: Player,
	// Hit confirmation overlays.
	hit_flash_timer: f32,
	shake_timer: f32,
	// Fixed-capacity object pools reused during the run.
	enemies: [MAX_ENEMIES]Enemy,
	bullets: [MAX_BULLETS]Bullet,
	enemy_bullets: [MAX_ENEMY_BULLETS]Enemy_Bullet,
	parts: [MAX_PARTS]Part,
	// Current part effects, rarity, and remaining limited-use shots.
	fuel_effect: Fuel_Effect,
	cog_effect: Cog_Effect,
	scrap_effect: Scrap_Effect,
	fuel_shots_remaining: int,
	fuel_shot_capacity: int,
	cog_shots_remaining: int,
	cog_shot_capacity: int,
	fuel_rarity: Part_Rarity,
	cog_rarity: Part_Rarity,
	scrap_rarity: Part_Rarity,
	grip_level: int,
	plating_level: int,
	// Run progression, score, and the temporary HUD message.
	spawn_timer: f32,
	elapsed: f32,
	score: int,
	kills: int,
	wave: int,
	state: Game_State,
	message: cstring,
	message_timer: f32,
}

// The following structures mirror the subset of LDtk JSON used by the game.
Level_Tile :: struct {
	px: [2]int `json:"px"`,
	src: [2]int `json:"src"`,
}

Level_Layer :: struct {
	identifier: string `json:"__identifier"`,
	grid_tiles: []Level_Tile `json:"gridTiles"`,
	entity_instances: []Level_Entity `json:"entityInstances"`,
}

Level_Entity :: struct {
	identifier: string `json:"__identifier"`,
	px: [2]int `json:"px"`,
}

Level_Definition :: struct {
	layer_instances: []Level_Layer `json:"layerInstances"`,
	px_wid: int `json:"pxWid"`,
	px_hei: int `json:"pxHei"`,
}

Level_File :: struct {
	levels: []Level_Definition `json:"levels"`,
}

// Arena_Tile is the render-ready form of an LDtk tile.
Arena_Tile :: struct {
	position: Vec2,
	source: rl.Rectangle,
}

// Level_Data contains bounded, runtime-friendly level information.
Level_Data :: struct {
	tiles: [MAX_LEVEL_TILES]Arena_Tile,
	tile_count: int,
	player_spawn: Vec2,
}

// Tuning contains gameplay values loaded from data/game.cfg.
Tuning :: struct {
	// Player movement and baseline firing cadence.
	player_speed: f32,
	player_health: f32,
	bullet_speed: f32,
	fire_interval: f32,
	grip_fire_interval_reduction: f32,

	// Wave pacing and enemy base scaling.
	spawn_interval: f32,
	spawn_interval_floor: f32,
	wave_duration: f32,
	spawn_interval_wave_reduction: f32,
	enemy_speed: f32,
	enemy_speed_wave_bonus: f32,
	enemy_base_health: int,
	enemy_health_wave_bonus: int,

	// Enemy spawn odds and type-specific movement/combat tuning.
	gunner_health_bonus: int,
	charger_health_bonus: int,
	charger_chance: f32,
	charger_chance_wave_bonus: f32,
	charger_chance_max: f32,
	gunner_chance: f32,
	gunner_chance_wave_bonus: f32,
	gunner_chance_max: f32,
	charger_speed_multiplier: f32,
	charger_charge_range: f32,
	charger_flash_duration: f32,
	charger_telegraph_duration: f32,
	charger_dash_duration: f32,
	charger_dash_speed_multiplier: f32,
	gunner_speed_multiplier: f32,
	charger_damage: int,
	scrapper_damage: int,
	gunner_damage: int,
	gunner_bullet_speed: f32,
	gunner_fire_interval: f32,
	gunner_attack_range: f32,
	gunner_retreat_range: f32,
	gunner_contact_range: f32,
	gunner_strafe_duration: f32,
	gunner_strafe_speed_multiplier: f32,
	gunner_strafe_cooldown: f32,
	gunner_dash_sound_lead_time: f32,

	// Collision windows and drop/rarity probabilities.
	bullet_threat_range: f32,
	bullet_threat_dot: f32,
	contact_attack_range: f32,
	contact_recover_duration: f32,
	damage_invulnerability_duration: f32,
	enemy_bullet_hit_range: f32,
	player_bullet_hit_range: f32,
	charger_player_bullet_hit_range: f32,
	scrapper_player_bullet_hit_range: f32,
	gunner_player_bullet_hit_range: f32,
	part_drop_chance: f32,
	rarity_rare_chance: f32,
	rarity_epic_chance: f32,

	// Fuel system effects and shot capacities.
	fuel_flame_damage: int,
	fuel_flame_speed: f32,
	fuel_flame_burn_damage: int,
	fuel_flame_burn_interval: f32,
	fuel_turbo_fire_multiplier: f32,
	fuel_flame_shots: int,
	fuel_turbo_shots: int,

	// Cog system effects and shot capacities.
	cog_heavy_damage: int,
	cog_spread_count: int,
	cog_spread_angle: f32,
	cog_heavy_shots: int,
	cog_spread_shots: int,

	// Scrap tradeoffs, shield timing, and pickup bonuses.
	scrap_glass_health: f32,
	scrap_glass_speed: f32,
	scrap_tank_health: f32,
	scrap_tank_speed: f32,
	scrap_tank_shield_recharge: f32,
	scrap_pickup_heal: f32,
	grip_speed_bonus: f32,
	plating_health_bonus: f32,
	plating_heal: f32,
	part_pickup_range: f32,
	message_duration: f32,
}

// Assets owns the textures, sounds, and music shared by the game loop.
Assets :: struct {
	player_texture: rl.Texture2D,
	weapon_texture: rl.Texture2D,
	tileset_texture: rl.Texture2D,
	scrap_texture: rl.Texture2D,
	crosshair_texture: rl.Texture2D,
	arrow_cursor_texture: rl.Texture2D,
	charger_texture: rl.Texture2D,
	scrapper_texture: rl.Texture2D,
	gunner_texture: rl.Texture2D,
	pickup_sound: rl.Sound,
	metal_hit_sound: rl.Sound,
	gunshot_sound: rl.Sound,
	gunner_dash_sound: rl.Sound,
	charger_dash_sound: rl.Sound,
	menu_music: rl.Music,
}
