package main

// Local leaderboard ranking, persistence, and run recording.
import rl "vendor:raylib"
import "core:fmt"
import "core:strconv"
import "core:strings"

leaderboard: Leaderboard
leaderboard_path: cstring = "data/leaderboard.txt"

// Inserts a score into descending order and discards it if it misses the top five.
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

// Loads validated comma-separated local scores; malformed records are skipped.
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

// Serializes the current leaderboard and reports file-write failures.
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

// Records a run only when it earned points and qualifies for the saved top five.
record_game_score :: proc() {
	if game.score <= 0 do return
	entry := Leaderboard_Entry{score = game.score, wave = game.wave, kills = game.kills}
	if insert_leaderboard_entry(entry) do save_leaderboard()
}

