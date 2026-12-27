extends SceneTree
## Headless match runner.
##
##   godot --headless --path . --script res://sim/cli/run_match.gd -- [options]
##
## Options:
##   --seed=N           match seed (default: random). Teams are also generated from it
##   --team-seed=N      generate teams from a separate seed (keep teams fixed, vary matches)
##   --blue=Q --red=Q   average player quality for each generated team (default 60)
##   --series=N         play N matches between the same two teams and print a summary
##   --quiet            single match: only print the final scoreboard


func _initialize() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	var db := SimChampionDB.load_from_json()
	if db.champions.is_empty():
		quit(1)
		return

	var seed_value: int = int(args.get("seed", str(randi())))
	var team_seed: int = int(args.get("team-seed", str(seed_value)))
	var blue_q := float(args.get("blue", "60"))
	var red_q := float(args.get("red", "60"))

	var team_rng := RandomNumberGenerator.new()
	team_rng.seed = team_seed
	var blue := SimTeam.generate(team_rng, db, blue_q)
	var red := SimTeam.generate(team_rng, db, red_q)
	while red.tag == blue.tag:
		red = SimTeam.generate(team_rng, db, red_q)

	var series := int(args.get("series", "0"))
	if series > 0:
		_run_series(blue, red, db, seed_value, series)
	else:
		var result := MatchSim.new(blue, red, db, seed_value).run()
		if args.has("quiet"):
			SimMatchPrinter.print_scoreboard(result)
		else:
			SimMatchPrinter.print_full(result)
		print("Replay this exact match with: --seed=%d --team-seed=%d --blue=%s --red=%s" % [seed_value, team_seed, blue_q, red_q])
	quit()


func _run_series(blue: SimTeam, red: SimTeam, db: SimChampionDB, base_seed: int, count: int) -> void:
	SimMatchPrinter.print_rosters(blue, red)
	var wins := [0, 0]
	var total_minutes := 0.0
	var total_kills := 0
	for i in count:
		var result := MatchSim.new(blue, red, db, base_seed + i).run()
		wins[result.winner] += 1
		total_minutes += result.duration
		total_kills += result.teams[0].total_kills() + result.teams[1].total_kills()
		if count <= 30:
			print(SimMatchPrinter.summary_line(result))
	print("")
	print("=== SERIES (%d games) ===" % count)
	print("   %s %d wins (%.0f%%)   %s %d wins (%.0f%%)" % [
		blue.tag, wins[0], 100.0 * wins[0] / count, red.tag, wins[1], 100.0 * wins[1] / count])
	print("   avg length %s   avg kills %.1f" % [SimMath.format_time(total_minutes / count), float(total_kills) / count])


func _parse_args(raw: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < raw.size():
		var a := raw[i]
		if a.begins_with("--"):
			a = a.substr(2)
			if "=" in a:
				var kv := a.split("=", true, 1)
				out[kv[0]] = kv[1]
			elif i + 1 < raw.size() and not raw[i + 1].begins_with("--"):
				out[a] = raw[i + 1]
				i += 1
			else:
				out[a] = "true"
		i += 1
	return out
