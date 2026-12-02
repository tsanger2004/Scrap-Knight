package main

import rl "vendor:raylib"
import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strconv"
import "core:strings"

game: Game
tuning: Tuning
assets: Assets
level: Level_Data
menu_target: rl.RenderTexture2D
menu_state: Menu_State
menu_volume: f32 = 0.75
menu_music_volume: f32 = 0.75
menu_fullscreen: bool
exit_requested: bool
menu_preview: [4]Menu_Preview
menu_preview_initialized: bool
tutorial_step: Tutorial_Step
tutorial_target: Vec2
tutorial_hold_timer: f32
tutorial_complete_timer: f32
tutorial_mouse_hold: f32
tutorial_title: cstring
tutorial_text: cstring
tutorial_enemy_dormant: bool
leaderboard: Leaderboard

leaderboard_path: cstring = "data/leaderboard.txt"
HIT_FLASH_DURATION :: 0.16
HIT_SHAKE_DURATION :: 0.20
HIT_SOUND_LEAD_TIME :: 0.1

// Basic vector helpers keep gameplay calculations independent of Raylib utility calls.
vec_add :: proc(a, b: Vec2) -> Vec2 { return Vec2{a.x + b.x, a.y + b.y} }
vec_sub :: proc(a, b: Vec2) -> Vec2 { return Vec2{a.x - b.x, a.y - b.y} }
vec_scale :: proc(a: Vec2, amount: f32) -> Vec2 { return Vec2{a.x * amount, a.y * amount} }
vec_length :: proc(a: Vec2) -> f32 { return math.sqrt(a.x*a.x + a.y*a.y) }
vec_normalize :: proc(a: Vec2) -> Vec2 {
	length := vec_length(a)
	if length < 0.001 do return Vec2{0, 0}
	return vec_scale(a, 1.0 / length)
}
// Returns the Euclidean distance between two world positions.
distance :: proc(a, b: Vec2) -> f32 { return vec_length(vec_sub(a, b)) }
// Returns a uniformly distributed floating-point value in the inclusive range.
random_range :: proc(low, high: f32) -> f32 { return low + rand.float32() * (high - low) }
play_sound_with_random_pitch :: proc(sound: rl.Sound, min_pitch, max_pitch: f32) {
	if !rl.IsSoundValid(sound) do return
	rl.SetSoundPitch(sound, random_range(min_pitch, max_pitch))
	rl.PlaySound(sound)
}
// Predicts whether a projectile will enter the target radius within the sound lead window.
projectile_hits_target_soon :: proc(projectile_pos, velocity, target_pos: Vec2, hit_range, lead_time: f32) -> bool {
	speed := vec_length(velocity)
	if speed < 0.001 do return false
	to_target := vec_sub(target_pos, projectile_pos)
	distance_to_target := vec_length(to_target)
	if distance_to_target <= hit_range do return true
	direction := vec_scale(velocity, 1.0 / speed)
	along_path := vec_dot(to_target, direction)
	if along_path <= 0 do return false
	perpendicular := vec_sub(to_target, vec_scale(direction, along_path))
	perpendicular_distance := vec_length(perpendicular)
	if perpendicular_distance > hit_range do return false
	impact_distance := along_path - math.sqrt(hit_range * hit_range - perpendicular_distance * perpendicular_distance)
	return impact_distance <= speed * lead_time
}
rarity_from_roll :: proc() -> Part_Rarity {
	roll := rand.float32()
	if roll < tuning.rarity_epic_chance do return .Epic
	if roll < tuning.rarity_epic_chance + tuning.rarity_rare_chance do return .Rare
	return .Common
}
rarity_scale :: proc(rarity: Part_Rarity) -> f32 {
	switch rarity {
	case .Common: return 1
	case .Rare: return 1.25
	case .Epic: return 1.5
	}
	return 1
}
shot_capacity_for_rarity :: proc(base_capacity: int, rarity: Part_Rarity) -> int {
	return clamp(int(f32(base_capacity) * rarity_scale(rarity)), 5, 15)
}
rarity_name :: proc(rarity: Part_Rarity) -> cstring {
	switch rarity {
	case .Common: return "COMMON"
	case .Rare: return "RARE"
	case .Epic: return "EPIC"
	}
	return "COMMON"
}
vec_perpendicular :: proc(a: Vec2) -> Vec2 { return Vec2{-a.y, a.x} }
vec_dot :: proc(a, b: Vec2) -> f32 { return a.x*b.x + a.y*b.y }
vec_rotate :: proc(a: Vec2, radians: f32) -> Vec2 {
	c := math.cos(radians)
	s := math.sin(radians)
	return Vec2{a.x*c - a.y*s, a.x*s + a.y*c}
}

camera_shake_offset :: proc() -> Vec2 {
	if game.shake_timer <= 0 do return Vec2{0, 0}
	intensity := game.shake_timer / HIT_SHAKE_DURATION
	return Vec2{
		math.sin(game.elapsed * 91) * 8 * intensity,
		math.cos(game.elapsed * 113) * 6 * intensity,
	}
}

score_for_enemy :: proc(kind: Enemy_Kind, wave: int) -> int {
	points := 100
	switch kind {
	case .Scrapper:
	case .Gunner: points = 150
	case .Charger: points = 250
	}
	return points + max(wave, 1) * 10
}

insert_leaderboard_entry :: proc(entry: Leaderboard_Entry) -> bool {
	insert_at := leaderboard.count
	for i in 0..<leaderboard.count {
		if entry.score > leaderboard.entries[i].score {
			insert_at = i
			break
		}
	}
	if insert_at >= MAX_LEADERBOARD_ENTRIES do return false
	last := min(leaderboard.count, MAX_LEADERBOARD_ENTRIES - 1)
	for i := last; i > insert_at; i -= 1 {
		leaderboard.entries[i] = leaderboard.entries[i - 1]
	}
	leaderboard.entries[insert_at] = entry
	leaderboard.count = min(leaderboard.count + 1, MAX_LEADERBOARD_ENTRIES)
	return true
}

load_leaderboard :: proc() {
	leaderboard = Leaderboard{}
	if !rl.FileExists(leaderboard_path) do return
	raw := rl.LoadFileText(leaderboard_path)
	if raw == nil {
		fmt.println("ERROR: Could not read data/leaderboard.txt.")
		return
	}
	defer rl.UnloadFileText(raw)

	lines, err := strings.split_lines(string(cstring(raw)))
	if err != nil {
		fmt.println("ERROR: Could not parse data/leaderboard.txt.")
		return
	}
	for line in lines {
		clean_line := strings.trim_space(line)
		if clean_line == "" do continue
		parts, split_err := strings.split_n(clean_line, ",", 3)
		if split_err != nil || len(parts) != 3 {
			fmt.println("WARNING: Ignoring malformed local leaderboard entry.")
			continue
		}
		score, score_ok := strconv.parse_int(strings.trim_space(parts[0]), 10)
		wave, wave_ok := strconv.parse_int(strings.trim_space(parts[1]), 10)
		kills, kills_ok := strconv.parse_int(strings.trim_space(parts[2]), 10)
		if !score_ok || !wave_ok || !kills_ok || score <= 0 || wave <= 0 || kills < 0 {
			fmt.println("WARNING: Ignoring invalid local leaderboard entry.")
			continue
		}
		insert_leaderboard_entry(Leaderboard_Entry{score = score, wave = wave, kills = kills})
	}
}

save_leaderboard :: proc() {
	builder: strings.Builder
	strings.builder_init(&builder)
	defer strings.builder_destroy(&builder)
	for i in 0..<leaderboard.count {
		entry := leaderboard.entries[i]
		fmt.sbprintf(&builder, "%d,%d,%d\n", entry.score, entry.wave, entry.kills)
	}
	text, err := strings.to_cstring(&builder)
	if err != nil {
		fmt.println("ERROR: Could not serialize local leaderboard.")
		return
	}
	if !rl.SaveFileText(leaderboard_path, cast([^]u8)text) {
		fmt.println("ERROR: Could not save data/leaderboard.txt.")
	}
}

record_game_score :: proc() {
	if game.score <= 0 do return
	entry := Leaderboard_Entry{score = game.score, wave = game.wave, kills = game.kills}
	if insert_leaderboard_entry(entry) do save_leaderboard()
}

// Clears the previous run and initializes player, weapon, and wave state.
reset_game :: proc() {
	game = Game{}
	game.player = Player{
		pos = level.player_spawn,
		health = tuning.player_health,
		max_health = tuning.player_health,
		shield_ready = false,
		speed = tuning.player_speed,
	}
	game.fuel_effect = .None
	game.cog_effect = .None
	game.scrap_effect = .None
	game.fuel_rarity = .Common
	game.cog_rarity = .Common
	game.scrap_rarity = .Common
	game.message = "SCAVENGE PARTS TO BUILD YOUR WEAPON"
	game.message_timer = tuning.message_duration
	game.wave = 1
	game.state = .Playing
}

clear_tutorial_entities :: proc() {
	for i in 0..<MAX_ENEMIES { game.enemies[i] = Enemy{} }
	for i in 0..<MAX_BULLETS { game.bullets[i] = Bullet{} }
	for i in 0..<MAX_ENEMY_BULLETS { game.enemy_bullets[i] = Enemy_Bullet{} }
	for i in 0..<MAX_PARTS { game.parts[i] = Part{} }
}

spawn_tutorial_enemy :: proc(pos: Vec2, kind: Enemy_Kind) {
	for i in 0..<MAX_ENEMIES {
		if game.enemies[i].alive do continue
		health := tuning.enemy_base_health
		speed := tuning.enemy_speed
		switch kind {
		case .Scrapper:
		case .Charger:
			health += tuning.charger_health_bonus
			speed *= tuning.charger_speed_multiplier
		case .Gunner:
			health += tuning.gunner_health_bonus
			speed *= tuning.gunner_speed_multiplier
		}
		game.enemies[i] = Enemy{
			pos = pos,
			kind = kind,
			state = .Chase,
			health = health,
			speed = speed,
			alive = true,
		}
		return
	}
}

spawn_tutorial_part :: proc(pos: Vec2, kind: Part_Kind, rarity: Part_Rarity) {
	for i in 0..<MAX_PARTS {
		if game.parts[i].alive do continue
		game.parts[i] = Part{pos = pos, kind = kind, rarity = rarity, alive = true}
		return
	}
}

tutorial_set_message :: proc(title, text: cstring) {
	tutorial_title = title
	tutorial_text = text
}

start_tutorial :: proc() {
	reset_game()
	clear_tutorial_entities()
	game.message_timer = 0
	tutorial_step = .Movement
	tutorial_target = Vec2{level.player_spawn.x - 220, level.player_spawn.y}
	tutorial_hold_timer = 0
	tutorial_complete_timer = 0
	tutorial_mouse_hold = 0
	tutorial_enemy_dormant = true
	tutorial_set_message("MOVEMENT", "Move into the glowing circle with WASD or the arrow keys.")
	menu_state = .Tutorial
}

// Finds an inactive enemy slot and spawns a tuned enemy on a random arena edge.
// CP4
enemy_boundary_margin :: proc(kind: Enemy_Kind) -> f32 {
	if kind == .Charger do return f32(CHARGER_RENDER_HALF_SIZE)
	if kind == .Scrapper do return f32(SCRAPPER_RENDER_HALF_SIZE)
	if kind == .Gunner do return f32(GUNNER_RENDER_HALF_SIZE)
	return 24
}

spawn_enemy :: proc() {
	for i in 0..<MAX_ENEMIES {
		if game.enemies[i].alive do continue
		edge := int(rand.int31() % 4)
		pos := Vec2{0, 0}
		switch edge {
		case 0: pos = Vec2{random_range(30, ARENA_W - 30), 30}
		case 1: pos = Vec2{random_range(30, ARENA_W - 30), ARENA_H - 30}
		case 2: pos = Vec2{30, random_range(30, ARENA_H - 30)}
		case 3: pos = Vec2{ARENA_W - 30, random_range(30, ARENA_H - 30)}
		}
		kind := Enemy_Kind.Scrapper
		health := tuning.enemy_base_health + game.wave / tuning.enemy_health_wave_bonus
		speed := tuning.enemy_speed + f32(game.wave) * tuning.enemy_speed_wave_bonus
		if rand.float32() < min(tuning.gunner_chance + f32(game.wave) * tuning.gunner_chance_wave_bonus, tuning.gunner_chance_max) {
			kind = .Gunner
			health += tuning.gunner_health_bonus
			speed *= tuning.gunner_speed_multiplier
		} else if rand.float32() < min(tuning.charger_chance + f32(game.wave) * tuning.charger_chance_wave_bonus, tuning.charger_chance_max) {
			kind = .Charger
			health += tuning.charger_health_bonus
			speed *= tuning.charger_speed_multiplier
		}
		margin := enemy_boundary_margin(kind)
		pos.x = clamp(pos.x, margin, f32(ARENA_W) - margin)
		pos.y = clamp(pos.y, margin, f32(ARENA_H) - margin)
		game.enemies[i] = Enemy{
			pos = pos,
			kind = kind,
			state = .Chase,
			health = health,
			speed = speed,
			alive = true,
		}
		return
	}
}

// Fires a hostile projectile from a Gunner toward the player's current position.
fire_enemy_bullet :: proc(enemy: ^Enemy) {
	for i in 0..<MAX_ENEMY_BULLETS {
		bullet := &game.enemy_bullets[i]
		if bullet.alive do continue
		muzzle_pos := vec_add(enemy.pos, Vec2{-20, 0})
		direction := vec_normalize(vec_sub(game.player.pos, muzzle_pos))
		bullet^ = Enemy_Bullet{
			pos = muzzle_pos,
			velocity = vec_scale(direction, tuning.gunner_bullet_speed),
			damage = tuning.gunner_damage,
			alive = true,
		}
		play_sound_with_random_pitch(assets.gunshot_sound, 0.94, 1.06)
		return
	}
}

// Finds an inactive pickup slot and creates a random weapon-part drop.
drop_part :: proc(pos: Vec2) {
	for i in 0..<MAX_PARTS {
		if game.parts[i].alive do continue
		kind := Part_Kind(rand.int31() % 3)
		rarity := rarity_from_roll()
		game.parts[i] = Part{pos = pos, kind = kind, rarity = rarity, alive = true}
		return
	}
}

// Adds one player bullet.
fire_one :: proc(direction: Vec2) -> bool {
	damage := 1
	if game.cog_effect == .Heavy && game.cog_shots_remaining > 0 do damage += int(f32(tuning.cog_heavy_damage) * rarity_scale(game.cog_rarity))
	if game.fuel_effect == .Flame && game.fuel_shots_remaining > 0 do damage += int(f32(tuning.fuel_flame_damage) * rarity_scale(game.fuel_rarity))
	bullet_speed := tuning.bullet_speed
	if game.fuel_effect == .Flame && game.fuel_shots_remaining > 0 do bullet_speed = tuning.fuel_flame_speed
	for i in 0..<MAX_BULLETS {
		if game.bullets[i].alive do continue
		game.bullets[i] = Bullet{
			pos = game.player.pos,
			velocity = vec_scale(direction, bullet_speed),
			damage = damage,
			flame = game.fuel_effect == .Flame && game.fuel_shots_remaining > 0,
			alive = true,
		}
		return true
	}
	return false
}

// Creates bullets for the active Cog and Fuel firing effects.
fire :: proc() {
	mouse := get_logical_mouse_position()
	direction := vec_normalize(vec_sub(mouse, game.player.pos))
	if vec_length(direction) < 0.1 do return
	fired := false
	if game.cog_effect == .Spread && game.cog_shots_remaining > 0 {
		if fire_one(direction) do fired = true
		spread_count := tuning.cog_spread_count
		spread_angle := tuning.cog_spread_angle
		if game.cog_rarity == .Rare do spread_angle *= 1.15
		if game.cog_rarity == .Epic do spread_angle *= 1.30
		if fire_one(vec_rotate(direction, spread_angle)) do fired = true
		if spread_count > 2 && fire_one(vec_rotate(direction, -spread_angle)) do fired = true
		if game.cog_rarity == .Rare {
			if fire_one(vec_rotate(direction, spread_angle * 1.8)) do fired = true
			if fire_one(vec_rotate(direction, -spread_angle * 1.8)) do fired = true
		}
		if game.cog_rarity == .Epic {
			if fire_one(vec_rotate(direction, spread_angle * 1.8)) do fired = true
			if fire_one(vec_rotate(direction, -spread_angle * 1.8)) do fired = true
			if fire_one(vec_rotate(direction, spread_angle * 2.5)) do fired = true
			if fire_one(vec_rotate(direction, -spread_angle * 2.5)) do fired = true
		}
	} else {
		fired = fire_one(direction)
	}
	if fired {
		play_sound_with_random_pitch(assets.gunshot_sound, 0.94, 1.06)
		if game.fuel_shots_remaining > 0 do game.fuel_shots_remaining -= 1
		if game.cog_shots_remaining > 0 do game.cog_shots_remaining -= 1
	}
}

// Reads movement input, applies bounded movement, and handles automatic firing.
// CP4
update_player :: proc(dt: f32) {
	movement := Vec2{0, 0}
	if rl.IsKeyDown(.W) || rl.IsKeyDown(.UP) do movement.y -= 1
	if rl.IsKeyDown(.S) || rl.IsKeyDown(.DOWN) do movement.y += 1
	if rl.IsKeyDown(.A) || rl.IsKeyDown(.LEFT) do movement.x -= 1
	if rl.IsKeyDown(.D) || rl.IsKeyDown(.RIGHT) do movement.x += 1
	movement = vec_normalize(movement)
	game.player.pos = vec_add(game.player.pos, vec_scale(movement, game.player.speed * dt))
	game.player.pos.x = clamp(game.player.pos.x, PLAYER_RENDER_HALF_SIZE, ARENA_W - PLAYER_RENDER_HALF_SIZE)
	game.player.pos.y = clamp(game.player.pos.y, PLAYER_RENDER_HALF_SIZE, ARENA_H - PLAYER_RENDER_HALF_SIZE)
	game.player.invulnerable = max(game.player.invulnerable - dt, 0)
	game.player.fire_timer -= dt
	fire_rate := tuning.fire_interval - f32(game.grip_level) * tuning.grip_fire_interval_reduction
	if game.fuel_effect == .Turbo && game.fuel_shots_remaining > 0 {
		turbo_multiplier := tuning.fuel_turbo_fire_multiplier
		if game.fuel_rarity == .Rare do turbo_multiplier *= 0.88
		if game.fuel_rarity == .Epic do turbo_multiplier *= 0.76
		fire_rate *= turbo_multiplier
	}
	if game.fuel_effect == .Flame && game.fuel_shots_remaining > 0 do fire_rate *= 1.10
	can_fire := menu_state != .Tutorial || !tutorial_enemy_dormant
	if can_fire && rl.IsMouseButtonDown(.LEFT) && game.player.fire_timer <= 0 {
		fire()
		game.player.fire_timer = fire_rate
	}
}

kill_enemy :: proc(enemy: ^Enemy) {
	enemy.alive = false
	game.kills += 1
	game.score += score_for_enemy(enemy.kind, game.wave)
	if menu_state != .Tutorial {
		if rand.float32() < tuning.part_drop_chance do drop_part(enemy.pos)
	}
}

// Advances burning damage and bullets, resolving each enemy's first collision.
update_bullets :: proc(dt: f32) {
	for i in 0..<MAX_ENEMIES {
		enemy := &game.enemies[i]
		if !enemy.alive do continue
		enemy.damage_flash_timer = max(enemy.damage_flash_timer - dt, 0)
		if enemy.burning {
			enemy.burning_tick_timer -= dt
			if enemy.burning_tick_timer <= 0 {
				enemy.health -= tuning.fuel_flame_burn_damage
				enemy.damage_flash_timer = 0.5
				enemy.burning_tick_timer += tuning.fuel_flame_burn_interval
				if enemy.health <= 0 {
					kill_enemy(enemy)
				}
			}
		}
	}
	for i in 0..<MAX_BULLETS {
		bullet := &game.bullets[i]
		if !bullet.alive do continue
		if !bullet.hit_sound_played {
			for enemy in game.enemies {
				if !enemy.alive do continue
				hit_range := player_bullet_hit_range_for_enemy(enemy.kind)
				if projectile_hits_target_soon(bullet.pos, bullet.velocity, enemy.pos, hit_range, HIT_SOUND_LEAD_TIME) {
					play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
					bullet.hit_sound_played = true
					break
				}
			}
		}
		bullet.pos = vec_add(bullet.pos, vec_scale(bullet.velocity, dt))
		if bullet.pos.x < 0 || bullet.pos.x > ARENA_W || bullet.pos.y < 0 || bullet.pos.y > ARENA_H {
			bullet.alive = false
			continue
		}
		for j in 0..<MAX_ENEMIES {
			enemy := &game.enemies[j]
			hit_range := player_bullet_hit_range_for_enemy(enemy.kind)
			if !enemy.alive || distance(bullet.pos, enemy.pos) > hit_range do continue
			enemy.health -= bullet.damage
			enemy.damage_flash_timer = 0.5
			if !bullet.hit_sound_played {
				play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
				bullet.hit_sound_played = true
			}
			if bullet.flame && !enemy.burning {
				enemy.burning = true
				enemy.burning_tick_timer = tuning.fuel_flame_burn_interval
			}
			bullet.alive = false
			if enemy.health <= 0 {
				kill_enemy(enemy)
			}
			break
		}
	}
}

player_bullet_hit_range_for_enemy :: proc(kind: Enemy_Kind) -> f32 {
	hit_range := tuning.player_bullet_hit_range
	if kind == .Charger do hit_range = tuning.charger_player_bullet_hit_range
	if kind == .Scrapper do hit_range = tuning.scrapper_player_bullet_hit_range
	if kind == .Gunner do hit_range = tuning.gunner_player_bullet_hit_range
	return hit_range
}

// Moves hostile projectiles and applies damage when one reaches the player.
update_enemy_bullets :: proc(dt: f32) {
	for i in 0..<MAX_ENEMY_BULLETS {
		bullet := &game.enemy_bullets[i]
		if !bullet.alive do continue
		if !bullet.hit_sound_played && game.player.invulnerable <= 0 &&
			projectile_hits_target_soon(bullet.pos, bullet.velocity, game.player.pos, tuning.enemy_bullet_hit_range, HIT_SOUND_LEAD_TIME) {
			play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
			bullet.hit_sound_played = true
		}
		bullet.pos = vec_add(bullet.pos, vec_scale(bullet.velocity, dt))
		if bullet.pos.x < 0 || bullet.pos.x > ARENA_W || bullet.pos.y < 0 || bullet.pos.y > ARENA_H {
			bullet.alive = false
			continue
		}
		if distance(bullet.pos, game.player.pos) < tuning.enemy_bullet_hit_range && game.player.invulnerable <= 0 {
			if !bullet.hit_sound_played {
				play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
				bullet.hit_sound_played = true
			}
			apply_player_damage(f32(bullet.damage))
			game.player.invulnerable = tuning.damage_invulnerability_duration
			bullet.alive = false
		}
	}
}

apply_player_damage :: proc(damage: f32) {
	if damage > 0 {
		game.hit_flash_timer = HIT_FLASH_DURATION
		game.shake_timer = HIT_SHAKE_DURATION
	}
	remaining_damage := damage
	if damage > 0 && game.scrap_effect == .Tank && game.player.shield_ready {
		game.player.shield_ready = false
		game.player.shield_recharge_timer = max(tuning.scrap_tank_shield_recharge, 0)
		remaining_damage = 0
	}
	if remaining_damage > 0 do game.player.health -= remaining_damage
}

update_player_shield :: proc(dt: f32) {
	if game.scrap_effect != .Tank || game.player.shield_ready do return
	game.player.shield_recharge_timer = max(game.player.shield_recharge_timer - dt, 0)
	if game.player.shield_recharge_timer <= 0 do game.player.shield_ready = true
}

player_bullet_approaches_enemy :: proc(enemy: ^Enemy, bullet: Bullet, threat_range: f32) -> bool {
	if !bullet.alive do return false
	to_enemy := vec_sub(enemy.pos, bullet.pos)
	return distance(bullet.pos, enemy.pos) < threat_range &&
		vec_dot(vec_normalize(bullet.velocity), vec_normalize(to_enemy)) > tuning.bullet_threat_dot
}

// Returns true when an approaching bullet will enter dodge range within the sound lead time.
gunner_dash_sound_is_due :: proc(enemy: ^Enemy) -> bool {
	for bullet in game.bullets {
		if !bullet.alive do continue
		to_enemy := vec_sub(enemy.pos, bullet.pos)
		bullet_distance := distance(bullet.pos, enemy.pos)
		approach_dot := vec_dot(vec_normalize(bullet.velocity), vec_normalize(to_enemy))
		if approach_dot <= tuning.bullet_threat_dot do continue
		if bullet_distance <= tuning.bullet_threat_range do return true
		closing_speed := vec_length(bullet.velocity) * approach_dot
		time_to_dodge_range := (bullet_distance - tuning.bullet_threat_range) / closing_speed
		if time_to_dodge_range <= tuning.gunner_dash_sound_lead_time do return true
	}
	return false
}

// Starts one committed Gunner dodge away from the nearest approaching bullet.
// CP4
begin_gunner_strafe :: proc(enemy: ^Enemy, index: int) -> bool {
	closest_bullet: Bullet
	closest_distance := tuning.bullet_threat_range
	found_threat := false
	for bullet in game.bullets {
		if !player_bullet_approaches_enemy(enemy, bullet, tuning.bullet_threat_range) do continue
		bullet_distance := distance(bullet.pos, enemy.pos)
		if !found_threat || bullet_distance < closest_distance {
			closest_bullet = bullet
			closest_distance = bullet_distance
			found_threat = true
		}
	}
	if !found_threat do return false

	bullet_direction := vec_normalize(closest_bullet.velocity)
	side := vec_perpendicular(bullet_direction)
	cross_track := vec_dot(vec_sub(enemy.pos, closest_bullet.pos), side)
	if cross_track < 0 || (cross_track > -0.001 && cross_track < 0.001 && index % 2 != 0) {
		side = vec_scale(side, -1)
	}
	enemy.strafe_direction = side
	enemy.state = .Strafe
	enemy.state_timer = tuning.gunner_strafe_duration
	enemy.strafe_cooldown_timer = tuning.gunner_strafe_cooldown
	if !enemy.gunner_dash_sound_played {
		play_sound_with_random_pitch(assets.gunner_dash_sound, 0.9, 1.1)
	}
	enemy.gunner_dash_sound_played = true
	return true
}

// Moves a Gunner along the direction selected when its dodge began.
strafe_from_bullets :: proc(enemy: ^Enemy, dt: f32) {
	enemy.pos = vec_add(enemy.pos, vec_scale(enemy.strafe_direction, enemy.speed * tuning.gunner_strafe_speed_multiplier * dt))
	margin := enemy_boundary_margin(enemy.kind)
	enemy.pos.x = clamp(enemy.pos.x, margin, f32(ARENA_W) - margin)
	enemy.pos.y = clamp(enemy.pos.y, margin, f32(ARENA_H) - margin)
}

enemy_separation :: proc(index: int, positions: []Vec2) -> Vec2 {
	separation := Vec2{0, 0}
	separation_distance :: 40.0
	for other_index in 0..<MAX_ENEMIES {
		if other_index == index || !game.enemies[other_index].alive do continue
		offset := vec_sub(positions[index], positions[other_index])
		gap := vec_length(offset)
		if gap >= separation_distance do continue
		if gap < 0.001 {
			angle := f32(min(index, other_index) * 31 + max(index, other_index) * 17) * 0.1
			offset = Vec2{math.cos(angle), math.sin(angle)}
			if index > other_index do offset = vec_scale(offset, -1)
			gap = 1
		}
		weight := (separation_distance - gap) / separation_distance
		separation = vec_add(separation, vec_scale(vec_normalize(offset), weight))
	}
	return separation
}

enemy_steering_direction :: proc(index: int, positions: []Vec2) -> Vec2 {
	direction := vec_normalize(vec_sub(game.player.pos, game.enemies[index].pos))
	separation := enemy_separation(index, positions)
	return vec_normalize(vec_add(direction, vec_scale(separation, 6.0)))
}

resolve_enemy_overlaps :: proc() {
	minimum_gap :: 32.0
	correction_threshold :: 30.0
	for _ in 0..<4 {
		for i in 0..<MAX_ENEMIES {
			if !game.enemies[i].alive do continue
			for j in i + 1..<MAX_ENEMIES {
				if !game.enemies[j].alive do continue
				offset := vec_sub(game.enemies[i].pos, game.enemies[j].pos)
				gap := vec_length(offset)
				if gap >= correction_threshold do continue
				if gap < 0.001 {
					angle := f32(i * 31 + j * 17) * 0.1
					offset = Vec2{math.cos(angle), math.sin(angle)}
					gap = 0
				}
				push := vec_scale(vec_normalize(offset), (minimum_gap - gap) * 0.5)
				game.enemies[i].pos = vec_add(game.enemies[i].pos, push)
				game.enemies[j].pos = vec_sub(game.enemies[j].pos, push)
				i_margin := enemy_boundary_margin(game.enemies[i].kind)
				j_margin := enemy_boundary_margin(game.enemies[j].kind)
				game.enemies[i].pos.x = clamp(game.enemies[i].pos.x, i_margin, f32(ARENA_W) - i_margin)
				game.enemies[i].pos.y = clamp(game.enemies[i].pos.y, i_margin, f32(ARENA_H) - i_margin)
				game.enemies[j].pos.x = clamp(game.enemies[j].pos.x, j_margin, f32(ARENA_W) - j_margin)
				game.enemies[j].pos.y = clamp(game.enemies[j].pos.y, j_margin, f32(ARENA_H) - j_margin)
			}
		}
	}
}

// Runs each enemy's state machine and applies contact or ranged attacks.
// CP4
update_enemies :: proc(dt: f32) {
	enemy_positions: [MAX_ENEMIES]Vec2
	for i in 0..<MAX_ENEMIES { enemy_positions[i] = game.enemies[i].pos }
	positions := enemy_positions[:]

	for i in 0..<MAX_ENEMIES {
		enemy := &game.enemies[i]
		if !enemy.alive do continue
		enemy.strafe_cooldown_timer = max(enemy.strafe_cooldown_timer - dt, 0)

		if menu_state == .Tutorial && tutorial_enemy_dormant &&
			(tutorial_step == .Approach_Enemy || tutorial_step == .Shoot_Enemy) {
			if distance(enemy.pos, game.player.pos) < tuning.contact_attack_range &&
				game.player.invulnerable <= 0 {
				play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
				apply_player_damage(f32(tuning.scrapper_damage))
				game.player.invulnerable = tuning.damage_invulnerability_duration
				tutorial_enemy_dormant = false
				tutorial_step = .Shoot_Enemy
				tutorial_set_message("SHOOT", "The enemy hit you. Aim at it and hold left click.")
			}
			continue
		}

		// CP4
		switch enemy.state {
		case .Chase:
			direction := enemy_steering_direction(i, positions)
			if enemy.kind == .Charger && distance(enemy.pos, game.player.pos) <= tuning.charger_charge_range {
				enemy.charge_direction = vec_normalize(vec_sub(game.player.pos, enemy.pos))
				enemy.state = .Charge_Flash
				enemy.state_timer = tuning.charger_flash_duration
				continue
			}
			if enemy.kind == .Gunner && distance(enemy.pos, game.player.pos) < tuning.gunner_attack_range {
				// CP4
				enemy.state = .Attack
				continue
			}
			// CP4 - Direct steering toward the player
			enemy.pos = vec_add(enemy.pos, vec_scale(direction, enemy.speed * dt))
			if distance(enemy.pos, game.player.pos) < 27 {
				// CP4
				enemy.state = .Attack
			}
		case .Charge_Flash:
			if enemy.kind != .Charger {
				enemy.state = .Chase
				continue
			}
			enemy.state_timer -= dt
			if enemy.state_timer <= 0 {
				enemy.state = .Charge_Telegraph
				enemy.state_timer = tuning.charger_telegraph_duration
				play_sound_with_random_pitch(assets.charger_dash_sound, 0.94, 1.06)
			}
		case .Charge_Telegraph:
			if enemy.kind != .Charger {
				enemy.state = .Chase
				continue
			}
			enemy.state_timer -= dt
			if enemy.state_timer <= 0 {
				enemy.state = .Charge_Dash
				enemy.state_timer = tuning.charger_dash_duration
			}
		case .Charge_Dash:
			if enemy.kind != .Charger {
				enemy.state = .Chase
				continue
			}
			dash_speed := enemy.speed * tuning.charger_dash_speed_multiplier
			enemy.pos = vec_add(enemy.pos, vec_scale(enemy.charge_direction, dash_speed * dt))
			margin := enemy_boundary_margin(enemy.kind)
			enemy.pos.x = clamp(enemy.pos.x, margin, f32(ARENA_W) - margin)
			enemy.pos.y = clamp(enemy.pos.y, margin, f32(ARENA_H) - margin)
			if distance(enemy.pos, game.player.pos) < tuning.contact_attack_range {
				if game.player.invulnerable <= 0 {
					play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
					apply_player_damage(f32(tuning.charger_damage))
					game.player.invulnerable = tuning.damage_invulnerability_duration
				}
				enemy.state = .Recover
				enemy.state_timer = tuning.contact_recover_duration
				continue
			}
			enemy.state_timer -= dt
			if enemy.state_timer <= 0 {
				enemy.state = .Recover
				enemy.state_timer = tuning.contact_recover_duration
			}
		case .Attack:
			if enemy.kind == .Gunner {
				player_distance := distance(enemy.pos, game.player.pos)
				if player_distance > tuning.gunner_retreat_range {
					// CP4
					enemy.state = .Chase
				} else {
					if player_distance < tuning.gunner_contact_range {
						retreat_direction := vec_normalize(vec_sub(enemy.pos, game.player.pos))
						if vec_length(retreat_direction) < 0.001 do retreat_direction = Vec2{1, 0}
						enemy.pos = vec_add(enemy.pos, vec_scale(retreat_direction, enemy.speed * dt))
						margin := enemy_boundary_margin(enemy.kind)
						enemy.pos.x = clamp(enemy.pos.x, margin, f32(ARENA_W) - margin)
						enemy.pos.y = clamp(enemy.pos.y, margin, f32(ARENA_H) - margin)
					}
					enemy.state_timer -= dt
					if enemy.state_timer <= 0 {
						fire_enemy_bullet(enemy)
						// CP4
						enemy.state = .Recover
						enemy.state_timer = tuning.gunner_fire_interval
					}
				}
				continue
			}
			if distance(enemy.pos, game.player.pos) >= tuning.contact_attack_range {
				// CP4
				enemy.state = .Chase
				continue
			}
			if game.player.invulnerable <= 0 {
				damage := tuning.scrapper_damage
				if enemy.kind == .Charger do damage = tuning.charger_damage
				play_sound_with_random_pitch(assets.metal_hit_sound, 0.9, 1.1)
				apply_player_damage(f32(damage))
				game.player.invulnerable = tuning.damage_invulnerability_duration
			}
			// CP4
			enemy.state = .Recover
			enemy.state_timer = tuning.contact_recover_duration
		case .Recover:
			if enemy.kind == .Gunner {
				player_distance := distance(enemy.pos, game.player.pos)
				sound_is_due := gunner_dash_sound_is_due(enemy)
				if !sound_is_due do enemy.gunner_dash_sound_played = false
				can_dodge := player_distance >= tuning.gunner_contact_range &&
					enemy.strafe_cooldown_timer <= 0
				if can_dodge && sound_is_due && !enemy.gunner_dash_sound_played {
					play_sound_with_random_pitch(assets.gunner_dash_sound, 0.9, 1.1)
					enemy.gunner_dash_sound_played = true
				}
				if can_dodge && begin_gunner_strafe(enemy, i) {
					continue
				}
			}
			enemy.state_timer -= dt
			if enemy.state_timer <= 0 {
				if enemy.kind == .Gunner {
					player_distance := distance(enemy.pos, game.player.pos)
					if player_distance > tuning.gunner_retreat_range {
						// CP4
						enemy.state = .Chase
					} else {
						// CP4
						enemy.state = .Attack
					}
				} else if distance(enemy.pos, game.player.pos) < tuning.contact_attack_range {
					// CP4
					enemy.state = .Attack
				} else {
					// CP4
					enemy.state = .Chase
				}
			}
		case .Strafe:
			if enemy.kind != .Gunner {
				// CP4
				enemy.state = .Chase
				continue
			}
			strafe_from_bullets(enemy, dt)
			enemy.state_timer -= dt
			if enemy.state_timer <= 0 {
				if distance(enemy.pos, game.player.pos) > tuning.gunner_retreat_range {
					// CP4
					enemy.state = .Chase
				} else {
					// CP4
					enemy.state = .Attack
				}
			}
		}
	}
	resolve_enemy_overlaps()
}

apply_scrap_effect :: proc(effect: Scrap_Effect, rarity: Part_Rarity) {
	game.player.max_health = tuning.player_health
	game.player.speed = tuning.player_speed
	game.player.shield_ready = effect == .Tank
	game.player.shield_recharge_timer = 0
	game.scrap_effect = effect
	game.scrap_rarity = rarity
	scale := rarity_scale(rarity)
	switch effect {
	case .Glass:
		game.player.max_health += tuning.scrap_glass_health * scale
		game.player.speed += tuning.scrap_glass_speed * scale
		game.message = fmt.ctprintf("%s GLASS SCRAP +5 HP", rarity_name(rarity))
	case .Tank:
		game.player.max_health += tuning.scrap_tank_health * scale
		game.player.speed += tuning.scrap_tank_speed * scale
		game.message = fmt.ctprintf("%s TANK SCRAP +5 HP", rarity_name(rarity))
	case .None:
		game.message = "SCRAP REMOVED"
	}
	game.player.max_health = max(game.player.max_health, 1)
	game.player.health = min(game.player.health, game.player.max_health)
	if effect != .None do game.player.health = min(game.player.health + tuning.scrap_pickup_heal, game.player.max_health)
	game.player.health = max(game.player.health, 1)
}

// Collects nearby drops and replaces the active effect in that drop's system.
collect_parts :: proc() {
	for i in 0..<MAX_PARTS {
		part := &game.parts[i]
		if !part.alive || distance(part.pos, game.player.pos) > tuning.part_pickup_range do continue
		part.alive = false
		play_sound_with_random_pitch(assets.pickup_sound, 0.92, 1.08)
		switch part.kind {
		case .Fuel:
			game.fuel_rarity = part.rarity
			if rand.float32() < 0.5 {
				game.fuel_effect = .Flame
				game.fuel_shot_capacity = shot_capacity_for_rarity(tuning.fuel_flame_shots, part.rarity)
				game.fuel_shots_remaining = game.fuel_shot_capacity
				game.message = fmt.ctprintf("%s FUEL: FLAME ROUNDS", rarity_name(part.rarity))
			} else {
				game.fuel_effect = .Turbo
				game.fuel_shot_capacity = shot_capacity_for_rarity(tuning.fuel_turbo_shots, part.rarity)
				game.fuel_shots_remaining = game.fuel_shot_capacity
				game.message = fmt.ctprintf("%s FUEL: TURBO FIRE", rarity_name(part.rarity))
			}
		case .Cog:
			game.cog_rarity = part.rarity
			if rand.float32() < 0.5 {
				game.cog_effect = .Heavy
				game.cog_shot_capacity = shot_capacity_for_rarity(tuning.cog_heavy_shots, part.rarity)
				game.cog_shots_remaining = game.cog_shot_capacity
				game.message = fmt.ctprintf("%s COG: HEAVY ROUNDS", rarity_name(part.rarity))
			} else {
				game.cog_effect = .Spread
				game.cog_shot_capacity = shot_capacity_for_rarity(tuning.cog_spread_shots, part.rarity)
				game.cog_shots_remaining = game.cog_shot_capacity
				game.message = fmt.ctprintf("%s COG: SPREAD PATTERN", rarity_name(part.rarity))
			}
		case .Scrap:
			if rand.float32() < 0.5 do apply_scrap_effect(.Glass, part.rarity)
			else do apply_scrap_effect(.Tank, part.rarity)
		}
		game.message_timer = tuning.message_duration
	}
}

// Advances the simulation in a fixed order and transitions to Game Over at zero health.
update_game :: proc(dt: f32) {
	switch game.state {
	case .Game_Over:
		if rl.IsKeyPressed(.R) do reset_game()
		return
	case .Playing:
		// All simulation changes happen in this update path.
		if rl.IsKeyPressed(.ESCAPE) {
			menu_state = .Paused
			return
		}
	}
	game.hit_flash_timer = max(game.hit_flash_timer - dt, 0)
	game.shake_timer = max(game.shake_timer - dt, 0)
	update_player_shield(dt)
	game.elapsed += dt
	game.wave = 1 + int(game.elapsed / tuning.wave_duration)
	game.spawn_timer -= dt
	spawn_rate := max(tuning.spawn_interval - f32(game.wave) * tuning.spawn_interval_wave_reduction, tuning.spawn_interval_floor)
	if game.spawn_timer <= 0 {
		spawn_enemy()
		game.spawn_timer = spawn_rate
	}
	update_player(dt)
	update_bullets(dt)
	update_enemies(dt)
	update_enemy_bullets(dt)
	collect_parts()
	game.message_timer -= dt
	if game.player.health <= 0 {
		game.state = .Game_Over
		record_game_score()
	}
}

init_menu_preview :: proc() {
	if menu_preview_initialized do return
	menu_preview[0] = Menu_Preview{pos = Vec2{220, 300}, direction = Vec2{1, 0}, change_timer = 1.0, kind = .Scrapper, alive = true}
	menu_preview[1] = Menu_Preview{pos = Vec2{960, 220}, direction = Vec2{0, 1}, change_timer = 1.4, kind = .Charger, alive = true}
	menu_preview[2] = Menu_Preview{pos = Vec2{1120, 560}, direction = Vec2{-1, 0}, change_timer = 1.8, kind = .Gunner, alive = true}
	menu_preview[3] = Menu_Preview{pos = Vec2{520, 620}, direction = Vec2{0, -1}, change_timer = 2.2, kind = .Scrapper, alive = true}
	menu_preview_initialized = true
}

update_menu_preview :: proc(dt: f32) {
	init_menu_preview()
	for i in 0..<4 {
		preview := &menu_preview[i]
		preview.change_timer -= dt
		if preview.change_timer <= 0 {
			angle := random_range(0, 6.28318530718)
			preview.direction = Vec2{math.cos(angle), math.sin(angle)}
			preview.change_timer = random_range(1.0, 3.0)
		}
		speed: f32 = 35
		if preview.kind == .Charger do speed = 48
		if preview.kind == .Gunner do speed = 28
		preview.pos = vec_add(preview.pos, vec_scale(preview.direction, speed * dt))
		margin := enemy_boundary_margin(preview.kind)
		if preview.pos.x < margin || preview.pos.x > f32(SCREEN_W) - margin {
			preview.direction.x *= -1
			preview.pos.x = clamp(preview.pos.x, margin, f32(SCREEN_W) - margin)
		}
		if preview.pos.y < margin || preview.pos.y > f32(ARENA_H) - margin {
			preview.direction.y *= -1
			preview.pos.y = clamp(preview.pos.y, margin, f32(ARENA_H) - margin)
		}
	}
}

update_pause_menu :: proc() {
	if rl.IsKeyPressed(.ESCAPE) do menu_state = .Playing
}

// Initializes Raylib and game data, then runs the update/draw loop until quit.
main :: proc() {
	rl.InitWindow(SCREEN_W, SCREEN_H, "Scrap Knight - Main Quest")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	rl.SetExitKey(.KEY_NULL)
	rl.ToggleFullscreen()
	tuning = load_tuning()
	level = load_level()
	assets = load_assets()
	load_leaderboard()
	defer unload_assets(&assets)
	menu_target = rl.LoadRenderTexture(SCREEN_W, SCREEN_H)
	defer rl.UnloadRenderTexture(menu_target)
	reset_game()
	menu_state = .Main
	menu_fullscreen = rl.IsWindowFullscreen()
	rl.SetMasterVolume(menu_volume)
	if rl.IsMusicValid(assets.menu_music) {
		rl.SetMusicVolume(assets.menu_music, menu_music_volume)
		assets.menu_music.looping = true
		rl.PlayMusicStream(assets.menu_music)
	}
	for !rl.WindowShouldClose() {
		if exit_requested do break
		if rl.IsMusicValid(assets.menu_music) do rl.UpdateMusicStream(assets.menu_music)
		switch menu_state {
		case .Playing:
			update_game(rl.GetFrameTime())
		case .Main:
			update_main_menu()
		case .Tutorial:
			update_menu_preview(rl.GetFrameTime())
			update_tutorial(rl.GetFrameTime())
		case .Settings:
			update_menu_preview(rl.GetFrameTime())
			update_settings()
		case .Paused:
			update_pause_menu()
		case .Leaderboard:
			update_leaderboard_menu()
		}
		menu_cursor_active := menu_state == .Main || menu_state == .Settings ||
			menu_state == .Paused || menu_state == .Leaderboard
		cursor_texture := assets.crosshair_texture
		if menu_cursor_active do cursor_texture = assets.arrow_cursor_texture
		custom_cursor_active := rl.IsTextureValid(cursor_texture)
		if custom_cursor_active {
			rl.HideCursor()
		} else {
			rl.ShowCursor()
		}
		rl.BeginDrawing()
		rl.BeginTextureMode(menu_target)
		switch menu_state {
		case .Playing:
			draw_game()
		case .Main:
			draw_main_menu()
		case .Tutorial:
			draw_tutorial()
		case .Settings:
			draw_settings()
		case .Paused:
			draw_game()
			draw_pause_menu()
		case .Leaderboard:
			draw_leaderboard_menu()
		}
		if custom_cursor_active {
			if menu_cursor_active {
				draw_arrow_cursor()
			} else {
				draw_crosshair()
			}
		}
		rl.EndTextureMode()
		rl.ClearBackground(rl.BLACK)
		display := get_display_rect()
		rl.DrawTexturePro(
			menu_target.texture,
			rl.Rectangle{0, 0, SCREEN_W, -SCREEN_H},
			display,
			Vec2{0, 0},
			0,
			rl.WHITE,
		)
		rl.EndDrawing()
	}
}
