package main

// File loading and ownership for the LDtk level, gameplay tuning, and Raylib assets.
import rl "vendor:raylib"
import "core:fmt"
import "core:encoding/json"
import "core:strconv"
import "core:strings"

// Runtime files are loaded relative to the project root.
config_path: cstring = "data/game.cfg"
level_path: cstring = "data/main_arena.ldtk"
tileset_path: cstring = "assets/Floor Tileset.png"
scrap_path: cstring = "assets/Scrap.png"
crosshair_path: cstring = "assets/Crosshair.png"
arrow_cursor_path: cstring = "assets/ArrowCursor.png"
charger_path: cstring = "assets/Charger.png"
scrapper_path: cstring = "assets/Scrapper.png"
gunner_path: cstring = "assets/Gunner.png"
player_path: cstring = "assets/Player.png"
weapon_path: cstring = "assets/Weapon.png"
menu_music_path: cstring = "assets/Nolan's Game-Menu Music.mp3"

// Loads the first LDtk level, copying tiles and the player spawn into fixed arrays.
load_level :: proc() -> Level_Data {
	level_data: Level_Data
	level_data.player_spawn = Vec2{ARENA_W / 2, ARENA_H / 2}
	raw := rl.LoadFileText(level_path)
	if raw == nil {
		fmt.println("ERROR: Could not load data/main_arena.ldtk; using an empty arena.")
		return level_data
	}
	defer rl.UnloadFileText(raw)

	level_file: Level_File
	err := json.unmarshal_string(string(cstring(raw)), &level_file)
	if err != nil || len(level_file.levels) == 0 {
		fmt.println("ERROR: Could not parse data/main_arena.ldtk; using an empty arena.")
		return level_data
	}
	// Only the first level's tile layer and player-spawn entity are needed at runtime.
	for layer in level_file.levels[0].layer_instances {
		if layer.identifier == "Tiles" {
			for tile in layer.grid_tiles {
				if level_data.tile_count >= MAX_LEVEL_TILES do break
				// LDtk coordinates and the 16-pixel source cells map directly to arena space.
				level_data.tiles[level_data.tile_count] = Arena_Tile{
					position = Vec2{f32(tile.px[0]), f32(tile.px[1])},
					source = rl.Rectangle{f32(tile.src[0]), f32(tile.src[1]), 16, 16},
				}
				level_data.tile_count += 1
			}
		}
		if layer.identifier == "Entities" {
			for entity in layer.entity_instances {
				if entity.identifier == "Player_Spawn" {
					level_data.player_spawn = Vec2{f32(entity.px[0]), f32(entity.px[1])}
				}
			}
		}
	}
	return level_data
}

// Loads default gameplay values, then overrides recognized keys from the config file.
load_tuning :: proc() -> Tuning {
	tuning := Tuning{
		player_speed = 250,
		player_health = 100,
		bullet_speed = 620,
		fire_interval = 0.25,
		grip_fire_interval_reduction = 0.025,

		spawn_interval = 1.2,
		spawn_interval_floor = 0.28,
		wave_duration = 20,
		spawn_interval_wave_reduction = 0.08,
		enemy_speed = 65,
		enemy_speed_wave_bonus = 3,
		enemy_base_health = 3,
		enemy_health_wave_bonus = 3,
		gunner_health_bonus = 2,
		charger_health_bonus = 3,
		charger_chance = 0.15,
		charger_chance_wave_bonus = 0.01,
		charger_chance_max = 0.35,
		gunner_chance = 0.12,
		gunner_chance_wave_bonus = 0.005,
		gunner_chance_max = 0.25,
		charger_speed_multiplier = 1.35,
		charger_charge_range = 240,
		charger_flash_duration = 0.3,
		charger_telegraph_duration = 0.55,
		charger_dash_duration = 0.48,
		charger_dash_speed_multiplier = 3.2,
		gunner_speed_multiplier = 0.85,
		charger_damage = 14,
		scrapper_damage = 8,
		gunner_damage = 10,
		gunner_bullet_speed = 300,
		gunner_fire_interval = 1.2,
		gunner_attack_range = 300,
		gunner_retreat_range = 320,
		gunner_contact_range = 150,
		gunner_strafe_duration = 0.35,
		gunner_strafe_speed_multiplier = 3.5,
		gunner_strafe_cooldown = 2.0,
		gunner_dash_sound_lead_time = 0.5,
		bullet_threat_range = 150,
		bullet_threat_dot = 0.65,
		contact_attack_range = 32,
		contact_recover_duration = 0.9,
		damage_invulnerability_duration = 0.65,
		enemy_bullet_hit_range = 20,
		player_bullet_hit_range = 22,
		charger_player_bullet_hit_range = 32,
		scrapper_player_bullet_hit_range = 32,
		gunner_player_bullet_hit_range = 32,
		part_drop_chance = 0.55,
		rarity_rare_chance = 0.25,
		rarity_epic_chance = 0.08,
		fuel_flame_damage = 1,
		fuel_flame_speed = 520,
		fuel_flame_burn_damage = 1,
		fuel_flame_burn_interval = 1.5,
		fuel_turbo_fire_multiplier = 0.55,
		fuel_flame_shots = 8,
		fuel_turbo_shots = 10,
		cog_heavy_damage = 2,
		cog_spread_count = 3,
		cog_spread_angle = 0.18,
		cog_heavy_shots = 8,
		cog_spread_shots = 6,
		scrap_glass_health = -30,
		scrap_glass_speed = 45,
		scrap_tank_health = 30,
		scrap_tank_speed = -35,
		scrap_tank_shield_recharge = 8,
		scrap_pickup_heal = 5,
		grip_speed_bonus = 18,
		plating_health_bonus = 12,
		plating_heal = 20,
		part_pickup_range = 30,
		message_duration = 2.5,
	}
	// A missing or unreadable file leaves the complete set of defaults in place.
	raw := rl.LoadFileText(config_path)
	if raw == nil {
		fmt.println("ERROR: Could not load data/game.cfg; using safe defaults.")
		return tuning
	}
	defer rl.UnloadFileText(raw)
	lines, err := strings.split_lines(string(cstring(raw)))
	if err != nil {
		fmt.println("ERROR: Could not parse data/game.cfg; using safe defaults.")
		return tuning
	}
	for line in lines {
		clean_line := strings.trim_space(line)
		if clean_line == "" || clean_line[0] == '#' do continue
		// Reads key=value entries; only keys handled by the switch below are applied.
		parts, split_err := strings.split_n(clean_line, "=", 2)
		if split_err != nil || len(parts) != 2 do continue
		key := strings.trim_space(parts[0])
		value := strconv.atof(strings.trim_space(parts[1]))
		switch key {
		// Player movement, weapons, and wave pacing.
		case "player_speed": tuning.player_speed = f32(value)
		case "player_health": tuning.player_health = f32(value)
		case "bullet_speed": tuning.bullet_speed = f32(value)
		case "fire_interval": tuning.fire_interval = f32(value)
		case "grip_fire_interval_reduction": tuning.grip_fire_interval_reduction = f32(value)

		case "spawn_interval": tuning.spawn_interval = f32(value)
		case "spawn_interval_floor": tuning.spawn_interval_floor = f32(value)
		case "wave_duration": tuning.wave_duration = f32(value)
		case "spawn_interval_wave_reduction": tuning.spawn_interval_wave_reduction = f32(value)
		case "enemy_speed": tuning.enemy_speed = f32(value)
		case "enemy_speed_wave_bonus": tuning.enemy_speed_wave_bonus = f32(value)
		case "enemy_base_health": tuning.enemy_base_health = int(value)
		case "enemy_health_wave_bonus": tuning.enemy_health_wave_bonus = int(value)
		case "gunner_health_bonus": tuning.gunner_health_bonus = int(value)
		case "charger_health_bonus": tuning.charger_health_bonus = int(value)
		case "charger_chance": tuning.charger_chance = f32(value)
		case "charger_chance_wave_bonus": tuning.charger_chance_wave_bonus = f32(value)
		case "charger_chance_max": tuning.charger_chance_max = f32(value)
		case "gunner_chance": tuning.gunner_chance = f32(value)
		case "gunner_chance_wave_bonus": tuning.gunner_chance_wave_bonus = f32(value)
		case "gunner_chance_max": tuning.gunner_chance_max = f32(value)
		// Enemy movement, attacks, telegraphs, and projectile behavior.
		case "charger_speed_multiplier": tuning.charger_speed_multiplier = f32(value)
		case "charger_charge_range": tuning.charger_charge_range = f32(value)
		case "charger_flash_duration": tuning.charger_flash_duration = f32(value)
		case "charger_telegraph_duration": tuning.charger_telegraph_duration = f32(value)
		case "charger_dash_duration": tuning.charger_dash_duration = f32(value)
		case "charger_dash_speed_multiplier": tuning.charger_dash_speed_multiplier = f32(value)
		case "gunner_speed_multiplier": tuning.gunner_speed_multiplier = f32(value)
		case "charger_damage": tuning.charger_damage = int(value)
		case "scrapper_damage": tuning.scrapper_damage = int(value)
		case "gunner_damage": tuning.gunner_damage = int(value)
		case "gunner_bullet_speed": tuning.gunner_bullet_speed = f32(value)
		case "gunner_fire_interval": tuning.gunner_fire_interval = f32(value)
		case "gunner_attack_range": tuning.gunner_attack_range = f32(value)
		case "gunner_retreat_range": tuning.gunner_retreat_range = f32(value)
		case "gunner_contact_range": tuning.gunner_contact_range = f32(value)
		case "gunner_strafe_duration": tuning.gunner_strafe_duration = f32(value)
		case "gunner_strafe_speed_multiplier": tuning.gunner_strafe_speed_multiplier = f32(value)
		case "gunner_strafe_cooldown": tuning.gunner_strafe_cooldown = f32(value)
		case "gunner_dash_sound_lead_time": tuning.gunner_dash_sound_lead_time = f32(value)
		case "bullet_threat_range": tuning.bullet_threat_range = f32(value)
		case "bullet_threat_dot": tuning.bullet_threat_dot = f32(value)
		case "contact_attack_range": tuning.contact_attack_range = f32(value)
		case "contact_recover_duration": tuning.contact_recover_duration = f32(value)
		case "damage_invulnerability_duration": tuning.damage_invulnerability_duration = f32(value)
		case "enemy_bullet_hit_range": tuning.enemy_bullet_hit_range = f32(value)
		case "player_bullet_hit_range": tuning.player_bullet_hit_range = f32(value)
		case "charger_player_bullet_hit_range": tuning.charger_player_bullet_hit_range = f32(value)
		case "scrapper_player_bullet_hit_range": tuning.scrapper_player_bullet_hit_range = f32(value)
		case "gunner_player_bullet_hit_range": tuning.gunner_player_bullet_hit_range = f32(value)
		// Drop probabilities and effect-specific balance.
		case "part_drop_chance": tuning.part_drop_chance = f32(value)
		case "rarity_rare_chance": tuning.rarity_rare_chance = f32(value)
		case "rarity_epic_chance": tuning.rarity_epic_chance = f32(value)
		case "fuel_flame_damage": tuning.fuel_flame_damage = int(value)
		case "fuel_flame_speed": tuning.fuel_flame_speed = f32(value)
		case "fuel_flame_burn_damage": tuning.fuel_flame_burn_damage = int(value)
		case "fuel_flame_burn_interval": tuning.fuel_flame_burn_interval = f32(value)
		case "fuel_turbo_fire_multiplier": tuning.fuel_turbo_fire_multiplier = f32(value)
		case "fuel_flame_shots": tuning.fuel_flame_shots = int(value)
		case "fuel_turbo_shots": tuning.fuel_turbo_shots = int(value)
		case "cog_heavy_damage": tuning.cog_heavy_damage = int(value)
		case "cog_spread_count": tuning.cog_spread_count = int(value)
		case "cog_spread_angle": tuning.cog_spread_angle = f32(value)
		case "cog_heavy_shots": tuning.cog_heavy_shots = int(value)
		case "cog_spread_shots": tuning.cog_spread_shots = int(value)
		case "scrap_glass_health": tuning.scrap_glass_health = f32(value)
		case "scrap_glass_speed": tuning.scrap_glass_speed = f32(value)
		case "scrap_tank_health": tuning.scrap_tank_health = f32(value)
		case "scrap_tank_speed": tuning.scrap_tank_speed = f32(value)
		case "scrap_tank_shield_recharge": tuning.scrap_tank_shield_recharge = f32(value)
		case "scrap_pickup_heal": tuning.scrap_pickup_heal = f32(value)
		case "grip_speed_bonus": tuning.grip_speed_bonus = f32(value)
		case "plating_health_bonus": tuning.plating_health_bonus = f32(value)
		case "plating_heal": tuning.plating_heal = f32(value)
		case "part_pickup_range": tuning.part_pickup_range = f32(value)
		case "message_duration": tuning.message_duration = f32(value)
		}
	}
	return tuning
}

// Loads the player sprite and other game assets, generating a fallback player texture if needed.
load_assets :: proc() -> Assets {
	rl.InitAudioDevice()
	// Keep the game playable if the player art is unavailable.
	player_texture := rl.LoadTexture(player_path)
	if !rl.IsTextureValid(player_texture) {
		fmt.println("ERROR: Could not load assets/Player.png; using a generated placeholder.")
		image := rl.GenImageChecked(32, 32, 4, 4, rl.LIME, rl.DARKGREEN)
		player_texture = rl.LoadTextureFromImage(image)
		rl.UnloadImage(image)
	}
	weapon_texture := rl.LoadTexture(weapon_path)
	if !rl.IsTextureValid(weapon_texture) {
		fmt.println("ERROR: Could not load assets/Weapon.png; player weapon will not be drawn.")
	}
	tileset_texture := rl.LoadTexture(tileset_path)
	if !rl.IsTextureValid(tileset_texture) {
		fmt.println("ERROR: Could not load assets/Floor Tileset.png; arena tiles will be blank.")
	}
	scrap_texture := rl.LoadTexture(scrap_path)
	if !rl.IsTextureValid(scrap_texture) {
		fmt.println("ERROR: Could not load assets/Scrap.png; pickup icons will use fallback colors.")
	}
	crosshair_texture := rl.LoadTexture(crosshair_path)
	if !rl.IsTextureValid(crosshair_texture) {
		fmt.println("ERROR: Could not load assets/Crosshair.png; using the system cursor.")
	}
	arrow_cursor_texture := rl.LoadTexture(arrow_cursor_path)
	if !rl.IsTextureValid(arrow_cursor_texture) {
		fmt.println("ERROR: Could not load assets/ArrowCursor.png; using the system cursor in menus.")
	}
	charger_texture := rl.LoadTexture(charger_path)
	if !rl.IsTextureValid(charger_texture) {
		fmt.println("ERROR: Could not load assets/Charger.png; using primitive Charger visuals.")
	}
	scrapper_texture := rl.LoadTexture(scrapper_path)
	if !rl.IsTextureValid(scrapper_texture) {
		fmt.println("ERROR: Could not load assets/Scrapper.png; using primitive Scrapper visuals.")
	}
	gunner_texture := rl.LoadTexture(gunner_path)
	if !rl.IsTextureValid(gunner_texture) {
		fmt.println("ERROR: Could not load assets/Gunner.png; using primitive Gunner visuals.")
	}
	pickup_sound := rl.LoadSound("assets/pickup.wav")
	if !rl.IsSoundValid(pickup_sound) {
		fmt.println("ERROR: Could not load assets/pickup.wav; pickups will be silent.")
	}
	metal_hit_sound := rl.LoadSound("assets/Metal.wav")
	if !rl.IsSoundValid(metal_hit_sound) {
		fmt.println("ERROR: Could not load assets/Metal.wav; hit sounds will be silent.")
	}
	gunshot_sound := rl.LoadSound("assets/gunshotsfx.wav")
	if rl.IsSoundValid(gunshot_sound) {
		rl.SetSoundVolume(gunshot_sound, 0.25)
	} else {
		fmt.println("ERROR: Could not load assets/gunshotsfx.wav; gunshots will be silent.")
	}
	gunner_dash_sound := rl.LoadSound("assets/swoosh.mp3")
	if !rl.IsSoundValid(gunner_dash_sound) {
		fmt.println("ERROR: Could not load assets/swoosh.mp3; Gunner dashes will be silent.")
	}
	charger_dash_sound := rl.LoadSound("assets/charger.wav")
	if rl.IsSoundValid(charger_dash_sound) {
		rl.SetSoundVolume(charger_dash_sound, 2.4)
	} else {
		fmt.println("ERROR: Could not load assets/charger.wav; Charger dashes will be silent.")
	}
	// Music is streamed so it can loop without loading the entire track as a sound effect.
	menu_music := rl.LoadMusicStream(menu_music_path)
	if !rl.IsMusicValid(menu_music) {
		fmt.println("ERROR: Could not load Nolan's Game-Menu Music.mp3; background music will be silent.")
	}
	return Assets{
		player_texture = player_texture,
		weapon_texture = weapon_texture,
		tileset_texture = tileset_texture,
		scrap_texture = scrap_texture,
		crosshair_texture = crosshair_texture,
		arrow_cursor_texture = arrow_cursor_texture,
		charger_texture = charger_texture,
		scrapper_texture = scrapper_texture,
		gunner_texture = gunner_texture,
		pickup_sound = pickup_sound,
		metal_hit_sound = metal_hit_sound,
		gunshot_sound = gunshot_sound,
		gunner_dash_sound = gunner_dash_sound,
		charger_dash_sound = charger_dash_sound,
		menu_music = menu_music,
	}
}

// Releases every Raylib resource acquired by load_assets.
unload_assets :: proc(assets: ^Assets) {
	rl.UnloadTexture(assets.player_texture)
	if rl.IsTextureValid(assets.weapon_texture) do rl.UnloadTexture(assets.weapon_texture)
	rl.UnloadTexture(assets.tileset_texture)
	rl.UnloadTexture(assets.scrap_texture)
	if rl.IsTextureValid(assets.crosshair_texture) do rl.UnloadTexture(assets.crosshair_texture)
	if rl.IsTextureValid(assets.arrow_cursor_texture) do rl.UnloadTexture(assets.arrow_cursor_texture)
	if rl.IsTextureValid(assets.charger_texture) do rl.UnloadTexture(assets.charger_texture)
	if rl.IsTextureValid(assets.scrapper_texture) do rl.UnloadTexture(assets.scrapper_texture)
	if rl.IsTextureValid(assets.gunner_texture) do rl.UnloadTexture(assets.gunner_texture)
	if rl.IsSoundValid(assets.pickup_sound) do rl.UnloadSound(assets.pickup_sound)
	if rl.IsSoundValid(assets.metal_hit_sound) do rl.UnloadSound(assets.metal_hit_sound)
	if rl.IsSoundValid(assets.gunshot_sound) do rl.UnloadSound(assets.gunshot_sound)
	if rl.IsSoundValid(assets.gunner_dash_sound) do rl.UnloadSound(assets.gunner_dash_sound)
	if rl.IsSoundValid(assets.charger_dash_sound) do rl.UnloadSound(assets.charger_dash_sound)
	if rl.IsMusicValid(assets.menu_music) do rl.UnloadMusicStream(assets.menu_music)
	rl.CloseAudioDevice()
}
