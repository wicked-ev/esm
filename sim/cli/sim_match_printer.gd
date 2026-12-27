class_name SimMatchPrinter
extends RefCounted
## Plain-text formatting of match data for the console. Kept separate from the
## simulation so a UI can consume the same SimResult later.


static func print_rosters(blue: SimTeam, red: SimTeam) -> void:
	for t in [blue, red]:
		print("%s [%s]  team OVR %d" % [t.name, t.tag, round(t.overall())])
		for role in SimEnums.ROLES:
			print("   %-8s %s" % [SimEnums.role_name(role), t.player_for(role).describe()])
		print("")


static func print_draft(result: SimResult) -> void:
	print("=== DRAFT ===")
	for line in result.draft.log_lines:
		print("   " + line)
	print("")


static func print_events(result: SimResult) -> void:
	print("=== PLAY-BY-PLAY ===")
	for e in result.events:
		var tag := "   "
		if e.side >= 0:
			tag = "[%s]" % ("B" if e.side == 0 else "R")
		print("%s %s %-9s %s" % [SimMath.format_time(e.time), tag, e.type_name(), e.text])
	print("")


static func print_scoreboard(result: SimResult) -> void:
	print("=== RESULT: %s win in %s%s ===" % [
		result.winner_state().team.name, SimMath.format_time(result.duration),
		" (time limit)" if result.decided_by_time_limit else ""])
	for st in result.teams:
		var outcome := "VICTORY" if st.side == result.winner else "DEFEAT"
		print("")
		print("%s  %s  %-7s  Kills %d  Gold %s  Towers %d  Inhibs %d  Dragons %d  Barons %d" % [
			SimEnums.side_name(st.side).to_upper(), st.display_name(), outcome, st.total_kills(),
			SimMath.format_gold(st.total_gold()), st.towers_destroyed, st.inhibitors_destroyed,
			st.dragons, st.barons])
		print("   %-8s %-14s %-13s %-9s %5s %7s  %s" % ["ROLE", "PLAYER", "CHAMPION", "K/D/A", "CS", "GOLD", "MASTERY/FORM"])
		for p in st.participants:
			print("   %-8s %-14s %-13s %-9s %5d %7s  %d / %+.1f" % [
				SimEnums.role_name(p.role), p.player.name, p.champion.name, p.kda(),
				int(p.cs), SimMath.format_gold(p.gold), int(p.mastery), p.form])
	print("")


static func print_full(result: SimResult) -> void:
	print_rosters(result.teams[0].team, result.teams[1].team)
	print_draft(result)
	print_events(result)
	print_scoreboard(result)


## One-line summary, for series/bulk runs.
static func summary_line(result: SimResult) -> String:
	var b := result.teams[0]
	var r := result.teams[1]
	return "seed %-10d %s %2d - %-2d %s   %s   winner: %s" % [
		result.match_seed, b.team.tag, b.total_kills(), r.total_kills(), r.team.tag,
		SimMath.format_time(result.duration), result.winner_state().team.tag]
