class_name SimDraft
extends RefCounted
## Simple pick/ban phase. Bans target the enemy's best comfort picks;
## picks greedily take the best (player mastery + a bit of noise) available.
## Swap this out later for a smarter draft AI (counters, comp synergy, meta).

const BAN_ORDER: Array[int] = [0, 1, 0, 1, 0, 1]
const PICK_ORDER: Array[int] = [0, 1, 1, 0, 0, 1, 1, 0, 0, 1]

var bans: Array[SimChampion] = []
var ban_sides: Array[int] = []
## side -> { role -> SimChampion }
var picks: Array[Dictionary] = [{}, {}]
## Human-readable record of the draft in order.
var log_lines: Array[String] = []


static func run(blue: SimTeam, red: SimTeam, db: SimChampionDB, rng: RandomNumberGenerator) -> SimDraft:
	var d := SimDraft.new()
	var teams: Array[SimTeam] = [blue, red]
	var taken: Dictionary[String, bool] = {}

	for side in BAN_ORDER:
		var ban := d._best_ban(teams[1 - side], db, taken)
		if ban == null:
			continue
		taken[ban.id] = true
		d.bans.append(ban)
		d.ban_sides.append(side)
		d.log_lines.append("%s bans %s" % [teams[side].tag, ban.name])

	for side in PICK_ORDER:
		var team := teams[side]
		var choice := d._best_pick(team, side, db, taken, rng)
		var role: int = choice[0]
		var champ: SimChampion = choice[1]
		taken[champ.id] = true
		d.picks[side][role] = champ
		d.log_lines.append("%s picks %s for %s (%s)" % [
			team.tag, champ.name, team.player_for(role).name, SimEnums.role_name(role)])
	return d


func champion_for(side: int, role: int) -> SimChampion:
	return picks[side].get(role)


func _best_ban(target: SimTeam, db: SimChampionDB, taken: Dictionary[String, bool]) -> SimChampion:
	var best: SimChampion = null
	var best_score := -1.0
	for role in SimEnums.ROLES:
		var pl := target.player_for(role)
		for id in pl.champion_pool:
			if taken.has(id):
				continue
			var c := db.find(id)
			if c == null:
				continue
			var threat: float = pl.champion_pool[id] * (0.6 + pl.overall() / 200.0)
			if threat > best_score:
				best_score = threat
				best = c
	return best


## Returns [role, champion].
func _best_pick(team: SimTeam, side: int, db: SimChampionDB, taken: Dictionary[String, bool], rng: RandomNumberGenerator) -> Array:
	var best_role := -1
	var best_champ: SimChampion = null
	var best_score := -INF
	for role in SimEnums.ROLES:
		if picks[side].has(role):
			continue
		var pl := team.player_for(role)
		for c in db.champions:
			if taken.has(c.id) or not c.can_play(role):
				continue
			var score := pl.mastery_on(c) + rng.randf() * 8.0
			if score > best_score:
				best_score = score
				best_role = role
				best_champ = c
	if best_champ == null:
		# Every in-role champion is gone: first open role takes anything left (off-role).
		for role in SimEnums.ROLES:
			if not picks[side].has(role):
				best_role = role
				break
		for c in db.champions:
			if not taken.has(c.id):
				best_champ = c
				break
	return [best_role, best_champ]
