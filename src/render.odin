package main

// Shared coordinate conversion and gameplay rendering.
import rl "vendor:raylib"
import "core:fmt"
import "core:math"

// Draws text horizontally centered within the game arena.
draw_centered_text :: proc(text: cstring, y: i32, font_size: i32, color: rl.Color) {
	x := (ARENA_W - rl.MeasureText(text, font_size)) / 2
	rl.DrawText(text, x, y, font_size, color)
}

// Centers the 16:9 logical canvas in the current render area without stretching it.
get_display_rect :: proc() -> rl.Rectangle {
	render_width := f32(rl.GetRenderWidth())
	render_height := f32(rl.GetRenderHeight())
	if render_width <= 0 || render_height <= 0 do return rl.Rectangle{0, 0, SCREEN_W, SCREEN_H}

	scale := min(render_width / f32(SCREEN_W), render_height / f32(SCREEN_H))
	display_width := f32(SCREEN_W) * scale
	display_height := f32(SCREEN_H) * scale
	return rl.Rectangle{
		(render_width - display_width) / 2,
		(render_height - display_height) / 2,
		display_width,
		display_height,
	}
}

// Computes the matching letterbox rectangle in screen coordinates for mouse input.
get_mouse_display_rect :: proc() -> rl.Rectangle {
	screen_width := f32(rl.GetScreenWidth())
	screen_height := f32(rl.GetScreenHeight())
	if screen_width <= 0 || screen_height <= 0 do return rl.Rectangle{0, 0, SCREEN_W, SCREEN_H}

	scale := min(screen_width / f32(SCREEN_W), screen_height / f32(SCREEN_H))
	display_width := f32(SCREEN_W) * scale
	display_height := f32(SCREEN_H) * scale
	return rl.Rectangle{
		(screen_width - display_width) / 2,
		(screen_height - display_height) / 2,
		display_width,
		display_height,
	}
}

// Converts the physical mouse position back to the game's fixed logical coordinates.
get_logical_mouse_position :: proc() -> Vec2 {
	mouse := rl.GetMousePosition()
	display := get_mouse_display_rect()
	if display.width <= 0 || display.height <= 0 do return mouse
	return Vec2{
		(mouse.x - display.x) * f32(SCREEN_W) / display.width,
		(mouse.y - display.y) * f32(SCREEN_H) / display.height,
	}
}

// Draws the custom aiming cursor centered at the logical mouse position.
draw_crosshair :: proc() {
	mouse := get_logical_mouse_position()
	rl.DrawTexturePro(
		assets.crosshair_texture,
		rl.Rectangle{0, 0, 16, 16},
		rl.Rectangle{mouse.x - 16, mouse.y - 16, 32, 32},
		Vec2{0, 0},
		0,
		rl.WHITE,
	)
}

// draw_player_sprite scales the player texture to PLAYER_RENDER_SIZE and aims the weapon toward the mouse.
draw_player_sprite :: proc(position: Vec2, tint: rl.Color) {
	size := f32(PLAYER_RENDER_SIZE)
	half_size := size / 2
	rl.DrawTexturePro(
		assets.player_texture,
		rl.Rectangle{0, 0, 32, 32},
		rl.Rectangle{position.x - half_size, position.y - half_size, size, size},
		Vec2{0, 0},
		0,
		tint,
	)
	aim := vec_normalize(vec_sub(get_logical_mouse_position(), position))
	if vec_length(aim) < 0.1 do aim = Vec2{1, 0}
	if rl.IsTextureValid(assets.weapon_texture) {
		// Compress the vertical orbit above the player while keeping the handle as rotation pivot.
		weapon_size := f32(32)
		weapon_orbit_x := f32(PLAYER_RENDER_HALF_SIZE * 0.6)
		weapon_orbit_y := f32(PLAYER_RENDER_HALF_SIZE - 4)
		if aim.y < 0 {
			weapon_orbit_top := f32(PLAYER_RENDER_HALF_SIZE * 0.4)
			weapon_orbit_y -= (weapon_orbit_y - weapon_orbit_top) * -aim.y
		}
		weapon_anchor := vec_add(position, Vec2{aim.x * weapon_orbit_x, aim.y * weapon_orbit_y})
		weapon_angle := math.atan2(aim.y, aim.x) * 57.29578
		rl.DrawTexturePro(
			assets.weapon_texture,
			rl.Rectangle{0, 0, f32(assets.weapon_texture.width), f32(assets.weapon_texture.height)},
			rl.Rectangle{weapon_anchor.x, weapon_anchor.y - weapon_size / 2, weapon_size, weapon_size},
			Vec2{0, weapon_size / 2},
			weapon_angle,
			tint,
		)
	}
}

// Draws a limited-use effect's remaining-shot count and proportional durability bar.
draw_durability_bar :: proc(label: cstring, shots_remaining, shot_capacity: int, y: i32, color: rl.Color) {
	bar_x: i32 = SIDEBAR_X + 25
	bar_width: i32 = 210
	bar_height: i32 = 12
	rl.DrawText(label, bar_x, y, 15, rl.LIGHTGRAY)
	if shot_capacity > 0 {
		rl.DrawText(fmt.ctprintf("%d / %d", max(shots_remaining, 0), shot_capacity), bar_x + 145, y, 14, rl.WHITE)
	} else {
		rl.DrawText("--", bar_x + 175, y, 14, rl.LIGHTGRAY)
	}
	bar_y := y + 19
	rl.DrawRectangle(bar_x, bar_y, bar_width, bar_height, rl.Color{38, 45, 51, 255})
	if shot_capacity > 0 {
		fill_ratio := clamp(f32(shots_remaining) / f32(shot_capacity), 0, 1)
		fill_width := i32(f32(bar_width) * fill_ratio)
		if fill_width > 0 do rl.DrawRectangle(bar_x, bar_y, fill_width, bar_height, color)
	}
}

// Selects effect labels and colors, then displays each part system's durability.
draw_weapon_status :: proc() {
	fuel_name: cstring = "FUEL  NONE"
	fuel_color := rl.ORANGE
	if game.fuel_effect == .Flame do fuel_name = "FUEL  FLAME"
	if game.fuel_effect == .Turbo {
		fuel_name = "FUEL  TURBO"
		fuel_color = rl.SKYBLUE
	}
	draw_durability_bar(fuel_name, game.fuel_shots_remaining, game.fuel_shot_capacity, 282, fuel_color)

	cog_name: cstring = "COG  NONE"
	cog_color := rl.GOLD
	if game.cog_effect == .Heavy do cog_name = "COG  HEAVY"
	if game.cog_effect == .Spread {
		cog_name = "COG  TRIDENT"
		cog_color = rl.PURPLE
	}
	draw_durability_bar(cog_name, game.cog_shots_remaining, game.cog_shot_capacity, 326, cog_color)

	scrap_name: cstring = "SCRAP  NONE"
	if game.scrap_effect == .Glass do scrap_name = "SCRAP  GLASS"
	if game.scrap_effect == .Tank do scrap_name = "SCRAP  TANK"
	rl.DrawText(scrap_name, SIDEBAR_X + 25, 370, 15, rl.LIGHTGRAY)
}

// draw_enemy_sprite scales a 32-by-32 texture to render_size; draw_enemy supplies the type-specific size.
draw_enemy_sprite :: proc(texture: rl.Texture2D, position: Vec2, render_size: i32, tint: rl.Color) {
	size := f32(render_size)
	half_size := size / 2
	rl.DrawTexturePro(
		texture,
		rl.Rectangle{0, 0, 32, 32},
		rl.Rectangle{position.x - half_size, position.y - half_size, size, size},
		Vec2{0, 0},
		0,
		tint,
	)
}

// Draws enemy-specific appearance, damage/burn feedback, and Charger telegraphs.
draw_enemy :: proc(enemy: Enemy) {
	color := rl.ORANGE
	if enemy.kind == .Charger {
		color = rl.RED
		if enemy.state == .Charge_Flash && int(enemy.state_timer * 18) % 2 == 0 do color = rl.WHITE
	}
	if enemy.kind == .Gunner do color = rl.PURPLE
	damage_flash := enemy.damage_flash_timer > 0
	if damage_flash do color = rl.RED
	if enemy.burning && !damage_flash do rl.DrawCircleV(enemy.pos, 23, rl.Color{255, 75, 10, 45})
	if enemy.kind == .Charger && rl.IsTextureValid(assets.charger_texture) {
		sprite_tint := rl.WHITE
		if enemy.state == .Charge_Flash && int(enemy.state_timer * 18) % 2 == 0 {
			sprite_tint = rl.Color{255, 185, 185, 255}
		}
		if damage_flash do sprite_tint = rl.RED
		draw_enemy_sprite(assets.charger_texture, enemy.pos, CHARGER_RENDER_SIZE, sprite_tint)
	} else if enemy.kind == .Scrapper && rl.IsTextureValid(assets.scrapper_texture) {
		sprite_tint := rl.WHITE
		if damage_flash do sprite_tint = rl.RED
		draw_enemy_sprite(assets.scrapper_texture, enemy.pos, SCRAPPER_RENDER_SIZE, sprite_tint)
	} else if enemy.kind == .Gunner && rl.IsTextureValid(assets.gunner_texture) {
		sprite_tint := rl.WHITE
		if damage_flash do sprite_tint = rl.RED
		draw_enemy_sprite(assets.gunner_texture, enemy.pos, GUNNER_RENDER_SIZE, sprite_tint)
	} else {
		rl.DrawCircleV(enemy.pos, 17, color)
		core_color := rl.Color{50, 35, 30, 255}
		if damage_flash do core_color = rl.RED
		rl.DrawCircleV(enemy.pos, 8, core_color)
	}
	if enemy.kind == .Charger && enemy.state == .Charge_Telegraph {
		// This arrow visualizes the direction already locked for the coming dash.
		indicator_color := rl.Color{255, 190, 40, 255}
		direction := enemy.charge_direction
		start := vec_add(enemy.pos, vec_scale(direction, 20))
		tip := vec_add(enemy.pos, vec_scale(direction, 72))
		head_base := vec_sub(tip, vec_scale(direction, 14))
		side := vec_scale(vec_perpendicular(direction), 9)
		rl.DrawLineEx(start, tip, 6, indicator_color)
		rl.DrawLineEx(tip, vec_add(head_base, side), 6, indicator_color)
		rl.DrawLineEx(tip, vec_sub(head_base, side), 6, indicator_color)
	}
	if enemy.burning && !damage_flash {
		flame_offsets := [6]Vec2{
			{-14, -10},
			{0, -18},
			{14, -10},
			{-15, 9},
			{0, 18},
			{15, 9},
		}
		for i in 0..<len(flame_offsets) {
			phase := game.elapsed * 22 + f32(i) * 2.4
			flicker := (math.sin(phase) + 1) * 0.5
			flame_pos := vec_add(enemy.pos, vec_add(flame_offsets[i], Vec2{0, -2 * flicker}))
			rl.DrawCircleV(flame_pos, 5 + flicker * 2, rl.Color{255, 75, 12, 210})
			rl.DrawCircleV(flame_pos, 2.5 + flicker, rl.GOLD)
		}
	}
}

// Renders the player's projectile with a separate brighter trail for Flame rounds.
draw_player_bullet :: proc(bullet: Bullet) {
	direction := vec_normalize(bullet.velocity)
	trail_start := vec_sub(bullet.pos, vec_scale(direction, 12))
	if bullet.flame {
		rl.DrawLineEx(trail_start, bullet.pos, 9, rl.Fade(rl.ORANGE, 0.35))
		rl.DrawLineEx(trail_start, bullet.pos, 4, rl.Fade(rl.GOLD, 0.8))
		rl.DrawCircleV(bullet.pos, 7, rl.Color{255, 95, 20, 100})
		rl.DrawCircleV(bullet.pos, 4, rl.GOLD)
	} else {
		rl.DrawLineEx(trail_start, bullet.pos, 2, rl.Fade(rl.YELLOW, 0.45))
		rl.DrawCircleV(bullet.pos, 4, rl.YELLOW)
	}
}

// Renders hostile Gunner shots with a contrasting warning-colored trail.
draw_enemy_bullet :: proc(bullet: Enemy_Bullet) {
	direction := vec_normalize(bullet.velocity)
	trail_start := vec_sub(bullet.pos, vec_scale(direction, 10))
	rl.DrawLineEx(trail_start, bullet.pos, 4, rl.Color{110, 18, 24, 255})
	rl.DrawLineEx(trail_start, bullet.pos, 2, rl.Color{255, 70, 70, 255})
}

// Starts the arena camera and scissor region using the current hit-shake offset.
begin_shaken_arena :: proc() {
	shake := camera_shake_offset()
	camera := rl.Camera2D{
		offset = Vec2{ARENA_W / 2 + shake.x, ARENA_H / 2 + shake.y},
		target = Vec2{ARENA_W / 2, ARENA_H / 2},
		rotation = 0,
		zoom = 1,
	}
	rl.BeginScissorMode(0, 0, ARENA_W, ARENA_H)
	rl.BeginMode2D(camera)
}

// Ends the camera and clipping region started by begin_shaken_arena.
end_shaken_arena :: proc() {
	rl.EndMode2D()
	rl.EndScissorMode()
}

// Draws the brief red overlay used to confirm player damage.
draw_hit_flash :: proc() {
	if game.hit_flash_timer <= 0 do return
	alpha := u8(110 * game.hit_flash_timer / HIT_FLASH_DURATION)
	rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{255, 0, 0, alpha})
}

// Shows Tank shield readiness or recharge progress; other Scrap effects have no shield.
draw_shield_status :: proc() {
	if game.scrap_effect != .Tank do return
	x := i32(SIDEBAR_X + 25)
	y := i32(224)
	rl.DrawRectangle(x, y, 210, 7, rl.Color{35, 45, 55, 255})
	if game.player.shield_ready {
		rl.DrawRectangle(x, y, 210, 7, rl.SKYBLUE)
		rl.DrawText("SHIELD READY", x, y + 9, 12, rl.SKYBLUE)
	} else {
		cooldown := max(tuning.scrap_tank_shield_recharge, 0.001)
		progress := 1 - game.player.shield_recharge_timer / cooldown
		rl.DrawRectangle(x, y, i32(210 * clamp(progress, 0, 1)), 7, rl.SKYBLUE)
		rl.DrawText(fmt.ctprintf("SHIELD RECHARGING %.1fs", game.player.shield_recharge_timer), x, y + 9, 12, rl.LIGHTGRAY)
	}
}

// Draws the arena, entities, HUD, and game-over overlay for the current frame.
draw_game :: proc() {
	rl.ClearBackground(rl.Color{16, 20, 25, 255})
	rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{25, 31, 35, 255})
	begin_shaken_arena()
	// World layers are drawn before the screen-space sidebar and status messages.
	for i in 0..<level.tile_count {
		tile := level.tiles[i]
		rl.DrawTextureRec(assets.tileset_texture, tile.source, tile.position, rl.WHITE)
	}
	for part in game.parts {
		if !part.alive do continue
		color := rl.GOLD
		if part.kind == .Cog do color = rl.ORANGE
		if part.kind == .Scrap do color = rl.SKYBLUE
		glow_color := rl.Color{190, 190, 190, 55}
		sprite_color := rl.WHITE
		glow_radius: f32 = 18
		switch part.rarity {
		case .Common:
			// Common items keep the neutral silver glow.
		case .Rare:
			glow_color = rl.Color{70, 160, 255, 90}
			sprite_color = rl.Color{180, 220, 255, 255}
			glow_radius = 22
		case .Epic:
			glow_color = rl.Color{210, 90, 255, 110}
			sprite_color = rl.Color{235, 190, 255, 255}
			glow_radius = 26
		}
		rl.DrawCircleV(part.pos, glow_radius, glow_color)
		rl.DrawCircleLines(i32(part.pos.x), i32(part.pos.y), glow_radius, glow_color)
		if rl.IsTextureValid(assets.scrap_texture) {
			source_x := 16
			if part.kind == .Cog do source_x = 0
			if part.kind == .Scrap do source_x = 32
			rl.DrawTexturePro(
				assets.scrap_texture,
				rl.Rectangle{f32(source_x), 0, 16, 16},
				rl.Rectangle{part.pos.x, part.pos.y, 32, 32},
				Vec2{16, 16},
				0,
				sprite_color,
			)
		} else {
			rl.DrawRectangleV(vec_sub(part.pos, Vec2{8, 8}), Vec2{16, 16}, color)
			rl.DrawRectangleLines(i32(part.pos.x - 8), i32(part.pos.y - 8), 16, 16, rl.WHITE)
		}
	}
	for bullet in game.bullets {
		if bullet.alive do draw_player_bullet(bullet)
	}
	for bullet in game.enemy_bullets {
		if bullet.alive do draw_enemy_bullet(bullet)
	}
	for enemy in game.enemies {
		if !enemy.alive do continue
		draw_enemy(enemy)
	}
	player_tint := rl.WHITE
	if game.player.invulnerable > 0 && int(game.elapsed * 24) % 2 == 0 {
		player_tint = rl.Fade(rl.WHITE, 0.3)
	}
	draw_player_sprite(game.player.pos, player_tint)
	end_shaken_arena()
	draw_hit_flash()
	rl.DrawRectangle(SIDEBAR_X, 0, SCREEN_W - SIDEBAR_X, SCREEN_H, rl.Color{13, 17, 21, 255})
	rl.DrawText("SCRAP KNIGHT", SIDEBAR_X + 24, 26, 28, rl.GOLD)
	rl.DrawText("SURVIVE THE SCRAPYARD", SIDEBAR_X + 25, 60, 14, rl.LIGHTGRAY)
	rl.DrawText(fmt.ctprintf("WAVE %d", game.wave), SIDEBAR_X + 25, 102, 24, rl.WHITE)
	rl.DrawText(fmt.ctprintf("KILLS %d", game.kills), SIDEBAR_X + 25, 133, 18, rl.LIGHTGRAY)
	rl.DrawText(fmt.ctprintf("SCORE %d", game.score), SIDEBAR_X + 25, 156, 18, rl.GOLD)
	rl.DrawText("HULL", SIDEBAR_X + 25, 180, 15, rl.LIGHTGRAY)
	rl.DrawRectangle(SIDEBAR_X + 25, 202, 210, 18, rl.Color{65, 28, 28, 255})
	rl.DrawRectangle(SIDEBAR_X + 25, 202, i32(210 * max(game.player.health, 0) / game.player.max_health), 18, rl.GREEN)
	rl.DrawText(fmt.ctprintf("%d / %d", int(max(game.player.health, 0)), int(game.player.max_health)), SIDEBAR_X + 82, 202, 14, rl.WHITE)
	draw_shield_status()
	rl.DrawText("WEAPON PARTS", SIDEBAR_X + 25, 255, 16, rl.GOLD)
	draw_weapon_status()
	rl.DrawText("WASD / ARROWS  MOVE", SIDEBAR_X + 25, 510, 14, rl.LIGHTGRAY)
	rl.DrawText("MOUSE  AIM + FIRE", SIDEBAR_X + 25, 534, 14, rl.LIGHTGRAY)
	rl.DrawText("COLLECT GLOWING PARTS", SIDEBAR_X + 25, 558, 14, rl.LIGHTGRAY)
	if game.message_timer > 0 do rl.DrawText(game.message, 25, ARENA_H - 34, 16, rl.GOLD)
	if game.state == .Game_Over {
		rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{0, 0, 0, 170})
		draw_centered_text("THE SCRAPYARD CLAIMED YOU", 285, 30, rl.RED)
		draw_centered_text(fmt.ctprintf("Wave %d  |  Kills %d  |  Score %d", game.wave, game.kills, game.score), 330, 18, rl.WHITE)
		draw_centered_text("PRESS R TO REBUILD", 375, 20, rl.GOLD)
		draw_centered_text("PRESS ESC TO RETURN TO MENU", 405, 20, rl.WHITE)
	}
}
