package main

// Core gameplay and the top-level application loop.
import rl "vendor:raylib"
import "core:math"
import "core:math/rand"

game: Game
tuning: Tuning
assets: Assets
level: Level_Data
menu_target: rl.RenderTexture2D
exit_requested: bool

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

// ##
// play_sound_with_random_pitch varies repeated sounds within the caller's pitch range without changing volume.
play_sound_with_random_pitch :: proc(sound: rl.Sound, min_pitch, max_pitch: f32) {
	if !rl.IsSoundValid(sound) do return
	rl.SetSoundPitch(sound, random_range(min_pitch, max_pitch))
	rl.PlaySound(sound)
}
// Predicts whether a projectile will enter the target radius within the sound lead window.
// The lateral distance rejects misses; the along-path entry distance estimates time to impact.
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
// Returns a 90-degree rotation of a vector.
vec_perpendicular :: proc(a: Vec2) -> Vec2 { return Vec2{-a.y, a.x} }
// Computes the scalar projection used for direction and aiming tests.
vec_dot :: proc(a, b: Vec2) -> f32 { return a.x*b.x + a.y*b.y }
// Rotates a vector around the origin by an angle in radians.
vec_rotate :: proc(a: Vec2, radians: f32) -> Vec2 {
	c := math.cos(radians)
	s := math.sin(radians)
	return Vec2{a.x*c - a.y*s, a.x*s + a.y*c}
}

// Produces a decaying, deterministic screen offset while the player is hit.
camera_shake_offset :: proc() -> Vec2 {
	if game.shake_timer <= 0 do return Vec2{0, 0}
	intensity := game.shake_timer / HIT_SHAKE_DURATION
	return Vec2{
		math.sin(game.elapsed * 91) * 8 * intensity,
		math.cos(game.elapsed * 113) * 6 * intensity,
	}
}

// Scores enemy kills by type and adds a small bonus for the current wave.
score_for_enemy :: proc(kind: Enemy_Kind, wave: int) -> int {
	points := 100
	switch kind {
	case .Scrapper:
	case .Gunner: points = 150
	case .Charger: points = 250
	}
	return points + max(wave, 1) * 10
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

// ##
// fire_one creates one bullet and applies active Heavy or Flame bonuses.
fire_one :: proc(direction: Vec2) -> bool {
	damage := 1
	// Heavy and Flame bonuses are applied only while their limited-use effect is active.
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

// ##
// fire aims toward the mouse, creates extra directions for Cog Spread, and spends active part shots.
// Each pellet is created by fire_one.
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
		// Durability is spent once per trigger, regardless of the number of spread pellets.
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
	// Active Fuel effects modify cadence; empty effects no longer affect firing.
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

// Applies shared score, kill-count, and drop behavior for every enemy death source.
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
	// Burn ticks are independent of new hits and stop when the shared kill path removes an enemy.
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
		// Cue the impact once before the actual collision; the hit loop below remains authoritative.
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

// Applies damage feedback and consumes the Tank shield before reducing health.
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

// Recharges the Tank shield and restores readiness when its timer expires.
update_player_shield :: proc(dt: f32) {
	if game.scrap_effect != .Tank || game.player.shield_ready do return
	game.player.shield_recharge_timer = max(game.player.shield_recharge_timer - dt, 0)
	if game.player.shield_recharge_timer <= 0 do game.player.shield_ready = true
}

// ##
// update_game advances waves and simulation; its spawn timer calls spawn_enemy, then it updates combat and pickups.
update_game :: proc(dt: f32) {
	switch game.state {
	case .Game_Over:
		if rl.IsKeyPressed(.R) do reset_game()
		if rl.IsKeyPressed(.ESCAPE) do menu_state = .Main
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
