package main

// Tutorial state, scripted lessons, and tutorial-specific rendering.
import rl "vendor:raylib"
import "core:fmt"

tutorial_step: Tutorial_Step
tutorial_target: Vec2
tutorial_hold_timer: f32
tutorial_complete_timer: f32
tutorial_mouse_hold: f32
tutorial_title: cstring
tutorial_text: cstring
tutorial_enemy_dormant: bool

// Clears active tutorial entities without changing the persistent level or asset data.
clear_tutorial_entities :: proc() {
	for i in 0..<MAX_ENEMIES { game.enemies[i] = Enemy{} }
	for i in 0..<MAX_BULLETS { game.bullets[i] = Bullet{} }
	for i in 0..<MAX_ENEMY_BULLETS { game.enemy_bullets[i] = Enemy_Bullet{} }
	for i in 0..<MAX_PARTS { game.parts[i] = Part{} }
}

// Places a tutorial enemy with the same base type adjustments used in normal runs.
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

// Adds a tutorial part at a fixed location and rarity for the guided pickup steps.
spawn_tutorial_part :: proc(pos: Vec2, kind: Part_Kind, rarity: Part_Rarity) {
	for i in 0..<MAX_PARTS {
		if game.parts[i].alive do continue
		game.parts[i] = Part{pos = pos, kind = kind, rarity = rarity, alive = true}
		return
	}
}

// Updates the text displayed in the tutorial prompt.
tutorial_set_message :: proc(title, text: cstring) {
	tutorial_title = title
	tutorial_text = text
}

// Resets the run and initializes the tutorial's first movement objective.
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

// Draws the guided tutorial scene, objectives, status panel, and completion overlay.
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

// ##
// update_tutorial advances movement, aiming, combat, and scripted part lessons using tutorial spawn helpers.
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

	// Each step waits for its input or pickup condition before revealing the next lesson.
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
				game.fuel_shot_capacity = shot_capacity_for_rarity(tuning.fuel_turbo_shots, .Rare)
				game.fuel_shots_remaining = game.fuel_shot_capacity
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
				game.cog_shot_capacity = shot_capacity_for_rarity(tuning.cog_spread_shots, .Epic)
				game.cog_shots_remaining = game.cog_shot_capacity
				tutorial_set_message("COG COLLECTED", "Epic Cog unlock: TRIDENT firing pattern.")
				tutorial_hold_timer = 2.5
				tutorial_step = .Explain_Cog
			}
		}
	case .Defeat_Enemies:
		// The final lesson reuses the normal combat updates before checking completion.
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

