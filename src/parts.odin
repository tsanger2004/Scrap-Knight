package main

// Part drops, rarity scaling, collection, and player effect application.
import "core:fmt"
import "core:math/rand"

// Rolls one rarity using the configured Epic and Rare probabilities.
rarity_from_roll :: proc() -> Part_Rarity {
	roll := rand.float32()
	if roll < tuning.rarity_epic_chance do return .Epic
	if roll < tuning.rarity_epic_chance + tuning.rarity_rare_chance do return .Rare
	return .Common
}
// Maps each rarity to the multiplier used by drops and part effects.
rarity_scale :: proc(rarity: Part_Rarity) -> f32 {
	switch rarity {
	case .Common: return 1
	case .Rare: return 1.25
	case .Epic: return 1.5
	}
	return 1
}
// Applies rarity scaling while keeping limited-use parts within the game's ammo bounds.
shot_capacity_for_rarity :: proc(base_capacity: int, rarity: Part_Rarity) -> int {
	return clamp(int(f32(base_capacity) * rarity_scale(rarity)), 5, 15)
}
// Returns the short label shown in pickup messages and interface text.
rarity_name :: proc(rarity: Part_Rarity) -> cstring {
	switch rarity {
	case .Common: return "COMMON"
	case .Rare: return "RARE"
	case .Epic: return "EPIC"
	}
	return "COMMON"
}
// ##
// drop_part creates a random kind and rarity; collect_parts activates the effect when the player picks it up.
drop_part :: proc(pos: Vec2) {
	for i in 0..<MAX_PARTS {
		if game.parts[i].alive do continue
		kind := Part_Kind(rand.int31() % 3)
		rarity := rarity_from_roll()
		game.parts[i] = Part{pos = pos, kind = kind, rarity = rarity, alive = true}
		return
	}
}

// ##
// apply_scrap_effect resets baseline stats, then applies Glass or Tank bonuses scaled by rarity.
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

//##
// collect_parts activates a pickup's Fuel, Cog, or Scrap effect, replacing the current effect in that category.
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

