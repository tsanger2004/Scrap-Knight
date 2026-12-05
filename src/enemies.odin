package main

// Enemy spawning, projectiles, movement, and combat state machines.
import "core:math"
import "core:math/rand"

// Keeps each enemy type inside the arena by its rendered half-size.
// CP4
enemy_boundary_margin :: proc(kind: Enemy_Kind) -> f32 {
	if kind == .Charger do return f32(CHARGER_RENDER_HALF_SIZE)
	if kind == .Scrapper do return f32(SCRAPPER_RENDER_HALF_SIZE)
	if kind == .Gunner do return f32(GUNNER_RENDER_HALF_SIZE)
	return 24
}

// ##
// spawn_enemy picks a free slot, chooses an arena edge and enemy type, then scales stats by the wave.
// update_game calls it whenever the wave-adjusted spawn timer expires.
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

// Returns the forgiving collision radius configured for this enemy type.
player_bullet_hit_range_for_enemy :: proc(kind: Enemy_Kind) -> f32 {
	hit_range := tuning.player_bullet_hit_range
	if kind == .Charger do hit_range = tuning.charger_player_bullet_hit_range
	if kind == .Scrapper do hit_range = tuning.scrapper_player_bullet_hit_range
	if kind == .Gunner do hit_range = tuning.gunner_player_bullet_hit_range
	return hit_range
}

// Moves hostile projectiles, cues likely impacts, and damages the player only on collision.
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

// True only when a live player bullet is close and moving toward this enemy.
player_bullet_approaches_enemy :: proc(enemy: ^Enemy, bullet: Bullet, threat_range: f32) -> bool {
	if !bullet.alive do return false
	to_enemy := vec_sub(enemy.pos, bullet.pos)
	return distance(bullet.pos, enemy.pos) < threat_range &&
		vec_dot(vec_normalize(bullet.velocity), vec_normalize(to_enemy)) > tuning.bullet_threat_dot
}

// Returns true if an incoming player bullet will reach the Gunner's dodge radius soon.
gunner_dash_sound_is_due :: proc(enemy: ^Enemy) -> bool {
	for bullet in game.bullets {
		if !bullet.alive do continue
		to_enemy := vec_sub(enemy.pos, bullet.pos)
		bullet_distance := distance(bullet.pos, enemy.pos)
		approach_dot := vec_dot(vec_normalize(bullet.velocity), vec_normalize(to_enemy))
		if approach_dot <= tuning.bullet_threat_dot do continue
		if bullet_distance <= tuning.bullet_threat_range do return true
		// The dot product projects bullet speed toward the enemy, excluding sideways motion.
		closing_speed := vec_length(bullet.velocity) * approach_dot
		time_to_dodge_range := (bullet_distance - tuning.bullet_threat_range) / closing_speed
		if time_to_dodge_range <= tuning.gunner_dash_sound_lead_time do return true
	}
	return false
}

// Commits a Gunner to dodging perpendicular to the nearest approaching bullet.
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

	// Choose the side that increases distance from the bullet; index breaks exact-center ties.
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

// ##
// enemy_separation calculates a weighted push away from living enemies within 40 units.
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

// ##
// enemy_steering_direction combines pursuit of the player with the push from enemy_separation.
enemy_steering_direction :: proc(index: int, positions: []Vec2) -> Vec2 {
	direction := vec_normalize(vec_sub(game.player.pos, game.enemies[index].pos))
	separation := enemy_separation(index, positions)
	return vec_normalize(vec_add(direction, vec_scale(separation, 6.0)))
}

// ##
// resolve_enemy_overlaps pushes close enemy pairs apart in four passes; update_enemies calls it after movement.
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
	// All Chasers use one position snapshot so steering updates do not depend on array order.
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
				// Lock the charge direction before the flash and telegraph begin.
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
				// The dash sound begins with the warning phase, before movement starts.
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
			// Follow the locked direction so the Charger cannot retarget during its dash.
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
						// Gunners fire once, then recover before attacking again.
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
				// Play the dash cue ahead of the threat radius, but keep dodge movement gated by cooldown.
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
	// Movement can still create close pairs, so resolve overlaps after all state updates.
	resolve_enemy_overlaps()
}

