package main

import rl "vendor:raylib"
import "core:fmt"
import "core:math"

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

get_logical_mouse_position :: proc() -> Vec2 {
	mouse := rl.GetMousePosition()
	display := get_mouse_display_rect()
	if display.width <= 0 || display.height <= 0 do return mouse
	return Vec2{
		(mouse.x - display.x) * f32(SCREEN_W) / display.width,
		(mouse.y - display.y) * f32(SCREEN_H) / display.height,
	}
}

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

draw_arrow_cursor :: proc() {
	mouse := get_logical_mouse_position()
	rl.DrawTextureV(assets.arrow_cursor_texture, mouse, rl.WHITE)
}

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

menu_button :: proc(label: cstring, y: i32) -> bool {
	width: i32 = 360
	height: i32 = 64
	x: i32 = (SCREEN_W - width) / 2
	rec := rl.Rectangle{f32(x), f32(y), f32(width), f32(height)}
	mouse := get_logical_mouse_position()
	hovered := rl.CheckCollisionPointRec(mouse, rec)
	color := rl.Color{55, 62, 67, 255}
	if hovered do color = rl.Color{95, 82, 48, 255}
	rl.DrawRectangleRounded(rec, 0.12, 8, color)
	rl.DrawRectangleRoundedLines(rec, 0.12, 8, rl.GOLD)
	text_width := rl.MeasureText(label, 28)
	rl.DrawText(label, x + (width - text_width) / 2, y + 18, 28, rl.WHITE)
	return hovered && rl.IsMouseButtonPressed(.LEFT)
}

draw_menu_background :: proc() {
	rl.ClearBackground(rl.Color{16, 20, 25, 255})
	rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{25, 31, 35, 255})
	if level.tile_count > 0 {
		for y: i32 = 0; y < SCREEN_H; y += 16 {
			for x: i32 = 0; x < SCREEN_W; x += 16 {
				level_x := int(x) % ARENA_W
				level_y := int(y) % ARENA_H
				source := rl.Rectangle{0, 0, 16, 16}
				found := false
				for i in 0..<level.tile_count {
					tile := level.tiles[i]
					if int(tile.position.x) == level_x && int(tile.position.y) == level_y {
						source = tile.source
						found = true
						break
					}
				}
				if found {
					rl.DrawTextureRec(
						assets.tileset_texture,
						source,
						Vec2{f32(x), f32(y)},
						rl.WHITE,
					)
				} else {
					rl.DrawRectangle(i32(x), i32(y), 16, 16, rl.Color{32, 38, 42, 255})
				}
			}
		}
	}
	for preview in menu_preview {
		if !preview.alive do continue
		color := rl.ORANGE
		if preview.kind == .Charger do color = rl.RED
		if preview.kind == .Gunner do color = rl.PURPLE
		if preview.kind == .Charger && rl.IsTextureValid(assets.charger_texture) {
			draw_enemy_sprite(assets.charger_texture, preview.pos, CHARGER_RENDER_SIZE, rl.Fade(rl.WHITE, 0.75))
		} else if preview.kind == .Scrapper && rl.IsTextureValid(assets.scrapper_texture) {
			draw_enemy_sprite(assets.scrapper_texture, preview.pos, SCRAPPER_RENDER_SIZE, rl.Fade(rl.WHITE, 0.75))
		} else if preview.kind == .Gunner && rl.IsTextureValid(assets.gunner_texture) {
			draw_enemy_sprite(assets.gunner_texture, preview.pos, GUNNER_RENDER_SIZE, rl.Fade(rl.WHITE, 0.75))
		} else {
			rl.DrawCircleV(preview.pos, 17, rl.Fade(color, 0.75))
			rl.DrawCircleV(preview.pos, 8, rl.Fade(rl.Color{50, 35, 30, 255}, 0.75))
		}
	}
	draw_player_sprite(level.player_spawn, rl.Fade(rl.WHITE, 0.8))
	rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{8, 12, 16, 150})
}

draw_main_menu :: proc() {
	draw_menu_background()
	rl.DrawText("SCRAP KNIGHT", (SCREEN_W - rl.MeasureText("SCRAP KNIGHT", 52)) / 2, 90, 52, rl.GOLD)
	rl.DrawText("MAIN QUEST", (SCREEN_W - rl.MeasureText("MAIN QUEST", 24)) / 2, 150, 24, rl.LIGHTGRAY)
	if menu_button("PLAY", 230) {
		reset_game()
		menu_state = .Playing
	}
	if menu_button("TUTORIAL", 310) do start_tutorial()
	if menu_button("SETTINGS", 390) do menu_state = .Settings
	if menu_button("LEADERBOARD", 470) do menu_state = .Leaderboard
	if menu_button("EXIT", 550) do exit_requested = true
}

update_main_menu :: proc() {
	update_menu_preview(rl.GetFrameTime())
	if rl.IsKeyPressed(.ESCAPE) do exit_requested = true
}

update_leaderboard_menu :: proc() {
	update_menu_preview(rl.GetFrameTime())
	if rl.IsKeyPressed(.ESCAPE) do menu_state = .Main
}

draw_leaderboard_menu :: proc() {
	draw_menu_background()
	rl.DrawText("LOCAL LEADERBOARD", 420, 70, 40, rl.GOLD)
	panel := rl.Rectangle{240, 140, 800, 420}
	rl.DrawRectangleRounded(panel, 0.05, 8, rl.Color{28, 35, 40, 245})
	rl.DrawRectangleRoundedLines(panel, 0.05, 8, rl.DARKGRAY)
	if leaderboard.count == 0 {
		rl.DrawText("NO RUNS SCORED YET", 480, 300, 24, rl.LIGHTGRAY)
	} else {
		for i in 0..<leaderboard.count {
			entry := leaderboard.entries[i]
			y := i32(190 + i * 58)
			rl.DrawText(
				fmt.ctprintf("%d.  %d POINTS", i + 1, entry.score),
				330,
				y,
				24,
				rl.WHITE,
			)
			rl.DrawText(
				fmt.ctprintf("WAVE %d     KILLS %d", entry.wave, entry.kills),
				700,
				y + 2,
				18,
				rl.LIGHTGRAY,
			)
		}
	}
	if menu_button("BACK", 590) do menu_state = .Main
}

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

draw_enemy_bullet :: proc(bullet: Enemy_Bullet) {
	direction := vec_normalize(bullet.velocity)
	trail_start := vec_sub(bullet.pos, vec_scale(direction, 10))
	rl.DrawLineEx(trail_start, bullet.pos, 4, rl.Color{110, 18, 24, 255})
	rl.DrawLineEx(trail_start, bullet.pos, 2, rl.Color{255, 70, 70, 255})
}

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

end_shaken_arena :: proc() {
	rl.EndMode2D()
	rl.EndScissorMode()
}

draw_hit_flash :: proc() {
	if game.hit_flash_timer <= 0 do return
	alpha := u8(110 * game.hit_flash_timer / HIT_FLASH_DURATION)
	rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{255, 0, 0, alpha})
}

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

draw_tutorial :: proc() {
	rl.ClearBackground(rl.Color{16, 20, 25, 255})
	rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{25, 31, 35, 255})
	begin_shaken_arena()
	for i in 0..<level.tile_count {
		tile := level.tiles[i]
		rl.DrawTextureRec(assets.tileset_texture, tile.source, tile.position, rl.WHITE)
	}

	if tutorial_step != .Defeat_Enemies && tutorial_step != .Complete {
		circle_color := rl.Color{80, 220, 255, 80}
		if tutorial_step == .Movement || tutorial_step == .Approach_Enemy do circle_color = rl.Color{80, 255, 120, 90}
		rl.DrawCircleV(tutorial_target, 42, circle_color)
		rl.DrawCircleLines(i32(tutorial_target.x), i32(tutorial_target.y), 42, rl.LIME)
		rl.DrawCircleLines(i32(tutorial_target.x), i32(tutorial_target.y), 34, rl.Fade(rl.WHITE, 0.7))
	}

	for part in game.parts {
		if !part.alive do continue
		glow_color := rl.Color{190, 190, 190, 90}
		sprite_color := rl.WHITE
		switch part.rarity {
		case .Common:
		case .Rare:
			glow_color = rl.Color{70, 160, 255, 110}
			sprite_color = rl.Color{180, 220, 255, 255}
		case .Epic:
			glow_color = rl.Color{210, 90, 255, 130}
			sprite_color = rl.Color{235, 190, 255, 255}
		}
		rl.DrawCircleV(part.pos, 24, glow_color)
		rl.DrawCircleLines(i32(part.pos.x), i32(part.pos.y), 24, glow_color)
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
			rl.DrawRectangleV(vec_sub(part.pos, Vec2{8, 8}), Vec2{16, 16}, rl.GOLD)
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

	panel := rl.Rectangle{170, ARENA_H - 116, 620, 82}
	rl.DrawRectangleRounded(panel, 0.08, 8, rl.Color{8, 12, 16, 235})
	rl.DrawRectangleRoundedLines(panel, 0.08, 8, rl.GOLD)
	rl.DrawText(tutorial_title, i32(panel.x + 20), i32(panel.y + 14), 20, rl.GOLD)
	rl.DrawText(tutorial_text, i32(panel.x + 20), i32(panel.y + 44), 16, rl.WHITE)

	if tutorial_step == .Complete {
		rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{0, 0, 0, 150})
		rl.DrawText("TUTORIAL COMPLETE", 260, 300, 38, rl.GOLD)
		rl.DrawText("You are ready for the scrapyard.", 310, 355, 22, rl.WHITE)
	}
	rl.DrawRectangle(SIDEBAR_X, 0, SCREEN_W - SIDEBAR_X, SCREEN_H, rl.Color{13, 17, 21, 255})
	rl.DrawText("SCRAP KNIGHT", SIDEBAR_X + 24, 26, 28, rl.GOLD)
	rl.DrawText("TUTORIAL", SIDEBAR_X + 25, 60, 14, rl.LIGHTGRAY)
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
}

update_tutorial :: proc(dt: f32) {
	if rl.IsKeyPressed(.ESCAPE) {
		menu_state = .Main
		return
	}
	game.hit_flash_timer = max(game.hit_flash_timer - dt, 0)
	game.shake_timer = max(game.shake_timer - dt, 0)
	update_player_shield(dt)
	game.elapsed += dt

	if tutorial_step == .Complete {
		tutorial_complete_timer -= dt
		if tutorial_complete_timer <= 0 do menu_state = .Main
		return
	}

	update_player(dt)

	switch tutorial_step {
	case .Movement:
		if distance(game.player.pos, tutorial_target) < 42 {
			tutorial_step = .Mouse_One
			tutorial_target = Vec2{590, 220}
			tutorial_mouse_hold = 0
			tutorial_set_message("MOUSE AIM", "Move your mouse inside the glowing circle.")
		}
	case .Mouse_One:
		mouse := get_logical_mouse_position()
		if distance(mouse, tutorial_target) < 42 {
			tutorial_mouse_hold += dt
			if tutorial_mouse_hold >= 0.45 {
				tutorial_step = .Mouse_Two
				tutorial_target = Vec2{690, 360}
				tutorial_mouse_hold = 0
			}
		} else do tutorial_mouse_hold = 0
	case .Mouse_Two:
		mouse := get_logical_mouse_position()
		if distance(mouse, tutorial_target) < 42 {
			tutorial_mouse_hold += dt
			if tutorial_mouse_hold >= 0.45 {
				tutorial_step = .Mouse_Three
				tutorial_target = Vec2{590, 500}
				tutorial_mouse_hold = 0
			}
		} else do tutorial_mouse_hold = 0
	case .Mouse_Three:
		mouse := get_logical_mouse_position()
		if distance(mouse, tutorial_target) < 42 {
			tutorial_mouse_hold += dt
			if tutorial_mouse_hold >= 0.45 {
				tutorial_step = .Approach_Enemy
				tutorial_target = Vec2{520, 360}
				spawn_tutorial_enemy(tutorial_target, .Scrapper)
				tutorial_set_message("APPROACH", "Walk close to the orange Scrapper.")
			}
		} else do tutorial_mouse_hold = 0
	case .Approach_Enemy:
		update_bullets(dt)
		update_enemies(dt)
	case .Shoot_Enemy:
		update_bullets(dt)
		update_enemies(dt)
		update_enemy_bullets(dt)
		found_enemy := false
		for enemy in game.enemies {
			if enemy.alive { found_enemy = true; break }
		}
		if !found_enemy {
			tutorial_step = .Collect_Scrap
			tutorial_target = Vec2{720, 360}
			spawn_tutorial_part(tutorial_target, .Scrap, .Common)
			tutorial_set_message("HULL SCRAP", "Collect the Common Scrap and upgrade your hull.")
		}
	case .Collect_Scrap:
		for i in 0..<MAX_PARTS {
			part := &game.parts[i]
			if !part.alive || part.kind != .Scrap do continue
			if distance(part.pos, game.player.pos) <= tuning.part_pickup_range {
				part.alive = false
				apply_scrap_effect(.Tank, .Common)
				tutorial_step = .Explain_Scrap
				tutorial_set_message("SCRAP COLLECTED", "Tank Scrap: higher health and shielding.")
				tutorial_hold_timer = 2.5
			}
		}
	case .Explain_Scrap:
		tutorial_hold_timer -= dt
		if tutorial_hold_timer <= 0 {
			tutorial_step = .Collect_Cog
			tutorial_target = Vec2{590, 360}
			spawn_tutorial_part(tutorial_target, .Cog, .Epic)
			tutorial_set_message("COLLECT THE COG", "Epic Cog unlock: TRIDENT firing pattern.")
		}
	case .Explain_Cog:
		tutorial_hold_timer -= dt
		if tutorial_hold_timer <= 0 {
			tutorial_step = .Collect_Fuel
			tutorial_target = Vec2{720, 360}
			spawn_tutorial_part(tutorial_target, .Fuel, .Rare)
			tutorial_set_message("COLLECT THE FUEL", "Rare Fuel unlock: TURBO fire.")
		}
	case .Collect_Fuel:
		for i in 0..<MAX_PARTS {
			part := &game.parts[i]
			if !part.alive || part.kind != .Fuel do continue
			if distance(part.pos, game.player.pos) <= tuning.part_pickup_range {
				part.alive = false
				game.fuel_effect = .Turbo
				game.fuel_rarity = .Rare
				tutorial_step = .Explain_Fuel
				tutorial_set_message("FUEL COLLECTED", "Rare Fuel unlock: TURBO fire.")
				tutorial_hold_timer = 2.5
			}
		}
	case .Explain_Fuel:
		tutorial_hold_timer -= dt
		if tutorial_hold_timer <= 0 {
			clear_tutorial_entities()
			spawn_tutorial_enemy(Vec2{440, 250}, .Scrapper)
			spawn_tutorial_enemy(Vec2{660, 250}, .Scrapper)
			spawn_tutorial_enemy(Vec2{440, 470}, .Charger)
			spawn_tutorial_enemy(Vec2{660, 470}, .Charger)
			spawn_tutorial_enemy(Vec2{550, 180}, .Gunner)
			spawn_tutorial_enemy(Vec2{550, 540}, .Gunner)
			tutorial_step = .Defeat_Enemies
			tutorial_set_message("FINAL TEST", "Defeat the Scrappers, Chargers, and Gunners.")
		}
	case .Collect_Cog:
		for i in 0..<MAX_PARTS {
			part := &game.parts[i]
			if !part.alive || part.kind != .Cog do continue
			if distance(part.pos, game.player.pos) <= tuning.part_pickup_range {
				part.alive = false
				game.cog_effect = .Spread
				game.cog_rarity = .Epic
				tutorial_set_message("COG COLLECTED", "Epic Cog unlock: TRIDENT firing pattern.")
				tutorial_hold_timer = 2.5
				tutorial_step = .Explain_Cog
			}
		}
	case .Defeat_Enemies:
		update_bullets(dt)
		update_enemies(dt)
		update_enemy_bullets(dt)
		alive_count := 0
		for enemy in game.enemies {
			if enemy.alive { alive_count += 1 }
		}
		if alive_count == 0 {
			tutorial_step = .Complete
			tutorial_complete_timer = 4
			tutorial_set_message("COMPLETE", "All tutorial enemies defeated.")
		}
	case .Complete:
	}
}

update_settings :: proc() {
	if rl.IsKeyPressed(.ESCAPE) do menu_state = .Main
	master_slider := rl.Rectangle{440, 300, 400, 24}
	music_slider := rl.Rectangle{440, 390, 400, 24}
	mouse := get_logical_mouse_position()
	if rl.IsMouseButtonDown(.LEFT) && rl.CheckCollisionPointRec(mouse, rl.Rectangle{master_slider.x - 10, master_slider.y - 10, master_slider.width + 20, master_slider.height + 20}) {
		menu_volume = (mouse.x - master_slider.x) / master_slider.width
		menu_volume = clamp(menu_volume, 0, 1)
		rl.SetMasterVolume(menu_volume)
	}
	if rl.IsMouseButtonDown(.LEFT) && rl.CheckCollisionPointRec(mouse, rl.Rectangle{music_slider.x - 10, music_slider.y - 10, music_slider.width + 20, music_slider.height + 20}) {
		menu_music_volume = (mouse.x - music_slider.x) / music_slider.width
		menu_music_volume = clamp(menu_music_volume, 0, 1)
		if rl.IsMusicValid(assets.menu_music) do rl.SetMusicVolume(assets.menu_music, menu_music_volume)
	}
	toggle := rl.Rectangle{440, 485, 200, 54}
	if rl.IsMouseButtonPressed(.LEFT) && rl.CheckCollisionPointRec(mouse, toggle) {
		rl.ToggleFullscreen()
		menu_fullscreen = rl.IsWindowFullscreen()
	}
}

draw_pause_menu :: proc() {
	rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{0, 0, 0, 185})
	rl.DrawText("PAUSED", 535, 190, 48, rl.GOLD)
	if menu_button("RESUME", 290) do menu_state = .Playing
	if menu_button("MAIN MENU", 370) do menu_state = .Main
}

draw_settings :: proc() {
	draw_menu_background()
	rl.DrawText("SETTINGS", 535, 60, 40, rl.GOLD)
	panel := rl.Rectangle{180, 140, 920, 430}
	rl.DrawRectangleRounded(panel, 0.05, 8, rl.Color{28, 35, 40, 255})
	rl.DrawRectangleRoundedLines(panel, 0.05, 8, rl.DARKGRAY)
	rl.DrawText("MASTER VOLUME", 440, 220, 24, rl.WHITE)
	slider := rl.Rectangle{440, 300, 400, 24}
	rl.DrawRectangleRounded(slider, 0.5, 8, rl.DARKGRAY)
	fill := rl.Rectangle{slider.x, slider.y, slider.width * menu_volume, slider.height}
	rl.DrawRectangleRounded(fill, 0.5, 8, rl.GOLD)
	thumb_x := i32(slider.x + slider.width * menu_volume)
	rl.DrawCircle(thumb_x, i32(slider.y + slider.height / 2), 14, rl.WHITE)
	rl.DrawText(fmt.ctprintf("%d%%", int(menu_volume * 100)), 860, 296, 24, rl.LIGHTGRAY)
	rl.DrawText("MUSIC VOLUME", 440, 340, 24, rl.WHITE)
	music_slider := rl.Rectangle{440, 390, 400, 24}
	rl.DrawRectangleRounded(music_slider, 0.5, 8, rl.DARKGRAY)
	music_fill := rl.Rectangle{music_slider.x, music_slider.y, music_slider.width * menu_music_volume, music_slider.height}
	rl.DrawRectangleRounded(music_fill, 0.5, 8, rl.GOLD)
	music_thumb_x := i32(music_slider.x + music_slider.width * menu_music_volume)
	rl.DrawCircle(music_thumb_x, i32(music_slider.y + music_slider.height / 2), 14, rl.WHITE)
	rl.DrawText(fmt.ctprintf("%d%%", int(menu_music_volume * 100)), 860, 386, 24, rl.LIGHTGRAY)
	rl.DrawText("FULLSCREEN", 440, 445, 24, rl.WHITE)
	toggle := rl.Rectangle{440, 485, 200, 54}
	toggle_color := rl.Color{80, 80, 80, 255}
	if menu_fullscreen do toggle_color = rl.LIME
	rl.DrawRectangleRounded(toggle, 0.5, 8, toggle_color)
	status: cstring = "OFF"
	status_x: i32 = 555
	if menu_fullscreen {
		status = "ON"
		status_x = 470
	}
	rl.DrawText(status, status_x, 501, 24, rl.WHITE)
	if menu_button("BACK", 590) do menu_state = .Main
}

// Draws the arena, entities, HUD, and game-over overlay for the current frame.
draw_game :: proc() {
	rl.ClearBackground(rl.Color{16, 20, 25, 255})
	rl.DrawRectangle(0, 0, ARENA_W, ARENA_H, rl.Color{25, 31, 35, 255})
	begin_shaken_arena()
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
		rl.DrawText("THE SCRAPYARD CLAIMED YOU", 220, 285, 30, rl.RED)
		rl.DrawText(fmt.ctprintf("Wave %d  |  Kills %d  |  Score %d", game.wave, game.kills, game.score), 300, 330, 18, rl.WHITE)
		rl.DrawText("PRESS R TO REBUILD", 355, 375, 20, rl.GOLD)
	}
}
