package main

// Menu screens, settings, and decorative background animation.
import rl "vendor:raylib"
import "core:fmt"
import "core:math"

menu_state: Menu_State
menu_volume: f32 = 0.75
menu_music_volume: f32 = 0.75
menu_fullscreen: bool
menu_preview: [4]Menu_Preview
menu_preview_initialized: bool

// Draws the menu cursor at its top-left anchor.
draw_arrow_cursor :: proc() {
	mouse := get_logical_mouse_position()
	rl.DrawTextureV(assets.arrow_cursor_texture, mouse, rl.WHITE)
}

// Creates the menu's decorative characters once; fixed poses keep the backdrop repeatable.
init_menu_preview :: proc() {
	if menu_preview_initialized do return
	menu_preview[0] = Menu_Preview{pos = Vec2{220, 300}, direction = Vec2{1, 0}, change_timer = 1.0, kind = .Scrapper, alive = true}
	menu_preview[1] = Menu_Preview{pos = Vec2{960, 220}, direction = Vec2{0, 1}, change_timer = 1.4, kind = .Charger, alive = true}
	menu_preview[2] = Menu_Preview{pos = Vec2{1120, 560}, direction = Vec2{-1, 0}, change_timer = 1.8, kind = .Gunner, alive = true}
	menu_preview[3] = Menu_Preview{pos = Vec2{520, 620}, direction = Vec2{0, -1}, change_timer = 2.2, kind = .Scrapper, alive = true}
	menu_preview_initialized = true
}

// Wanders menu characters around the viewport and reflects them off its edges.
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

// Escape returns from pause without resetting the current run.
update_pause_menu :: proc() {
	if rl.IsKeyPressed(.ESCAPE) do menu_state = .Playing
}

// Draws a centered menu button and reports a click on its hovered area.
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

// Tiles a dimmed version of the arena behind menu panels and moving previews.
draw_menu_background :: proc() {
	rl.ClearBackground(rl.Color{16, 20, 25, 255})
	rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{25, 31, 35, 255})
	if level.tile_count > 0 {
		// Match each logical tile coordinate to its source rectangle from LDtk.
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

// Draws the title screen and routes each button to its corresponding menu action.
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

// Advances decorative characters and supports Escape-to-exit from the title screen.
update_main_menu :: proc() {
	update_menu_preview(rl.GetFrameTime())
	if rl.IsKeyPressed(.ESCAPE) do exit_requested = true
}

// Keeps the menu preview moving while allowing Escape to return to the title screen.
update_leaderboard_menu :: proc() {
	update_menu_preview(rl.GetFrameTime())
	if rl.IsKeyPressed(.ESCAPE) do menu_state = .Main
}

// Displays saved scores in their already-sorted order.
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

// Applies mouse input to the two independent audio controls and fullscreen toggle.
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

// Draws the pause overlay and lets the player resume or return to the title screen.
draw_pause_menu :: proc() {
	rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{0, 0, 0, 185})
	rl.DrawText("PAUSED", 535, 190, 48, rl.GOLD)
	if menu_button("RESUME", 290) do menu_state = .Playing
	if menu_button("MAIN MENU", 370) do menu_state = .Main
}

// Displays master/music sliders and the fullscreen control.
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

