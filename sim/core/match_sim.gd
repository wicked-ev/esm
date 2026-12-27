class_name MatchSim
extends RefCounted
## Minute-by-minute abstract simulation of a single 5v5 match.
## Pure data (no nodes), so it runs headless, in bulk, or behind a UI later.
## Same teams + same seed => identical match.
##
## Flow per minute:
##   income -> (laning phase: lane trades, ganks, early towers)
##          or (mid/late: teamfights, pick-offs, sieges)
##          -> neutral objectives (dragon, baron)
## The game ends when a Nexus falls.

const BLUE := 0
const RED := 1

const MAX_MINUTES := 75
const LANING_END := 14
const FIRST_DRAGON := 5
const DRAGON_RESPAWN := 5
const FIRST_BARON := 20
const BARON_RESPAWN := 6
const BARON_DURATION := 3.0
const INHIB_RESPAWN := 5.0

## Tuning knobs for how decisive power differences are.
const FIGHT_SHARPNESS := 3.0
const FIGHT_NOISE := 0.12

const PASSIVE_GOLD := 125.0
const KILL_GOLD := 300.0
const FIRST_BLOOD_BONUS := 100.0
const ASSIST_GOLD := 150.0  # split between assisters
const TOWER_GOLD := 100.0   # per member of the attacking team
const INHIB_GOLD := 50.0

const _CS_PER_MIN := {
	SimEnums.Role.TOP: 7.5, SimEnums.Role.JUNGLE: 5.5, SimEnums.Role.MID: 8.0,
	SimEnums.Role.BOT: 8.5, SimEnums.Role.SUPPORT: 1.0,
}
const _FIGHT_LOCATIONS := ["in the river", "in the blue-side jungle", "in the red-side jungle",
	"at mid lane", "in the bot side jungle", "near the top lane tower"]

var match_seed: int
var rng := RandomNumberGenerator.new()
var db: SimChampionDB
var draft: SimDraft
var teams: Array[SimTeamState] = []
var events: Array[SimEvent] = []

var minute := 0
var winner := -1

var _sub := 0.0
var _next_dragon := FIRST_DRAGON
var _next_baron := FIRST_BARON
var _dragon_soul_claimed := false
var _first_blood := false
var _last_fight_margin := 0
var _time_limit := false


func _init(blue: SimTeam, red: SimTeam, p_db: SimChampionDB, p_seed: int) -> void:
	assert(blue.is_complete() and red.is_complete(), "Both teams need a full 5-role roster")
	match_seed = p_seed
	rng.seed = p_seed
	db = p_db
	draft = SimDraft.run(blue, red, db, rng)
	teams = [SimTeamState.new(BLUE, blue, draft, rng), SimTeamState.new(RED, red, draft, rng)]


## Convenience: two random teams of the given quality.
static func generated(p_seed: int, p_db: SimChampionDB, blue_quality := 60.0, red_quality := 60.0) -> MatchSim:
	var team_rng := RandomNumberGenerator.new()
	team_rng.seed = p_seed
	var blue := SimTeam.generate(team_rng, p_db, blue_quality)
	var red := SimTeam.generate(team_rng, p_db, red_quality)
	while red.tag == blue.tag:
		red = SimTeam.generate(team_rng, p_db, red_quality)
	return MatchSim.new(blue, red, p_db, p_seed)


func run() -> SimResult:
	_log(SimEvent.Type.INFO, -1, "%s vs %s - minions are spawning" % [teams[BLUE].display_name(), teams[RED].display_name()])
	for m in range(1, MAX_MINUTES + 1):
		minute = m
		_sub = 0.0
		_respawn_inhibitors()
		_income_tick()
		if m < LANING_END:
			_laning_tick()
		else:
			if m == LANING_END:
				_log(SimEvent.Type.INFO, -1, "Laning phase ends. Gold: %s %s - %s %s" % [
					teams[BLUE].team.tag, SimMath.format_gold(teams[BLUE].total_gold()),
					SimMath.format_gold(teams[RED].total_gold()), teams[RED].team.tag])
			_mid_late_tick()
		if winner == -1:
			_objective_tick()
		if winner != -1:
			break

	if winner == -1:
		_time_limit = true
		winner = BLUE if teams[BLUE].total_gold() >= teams[RED].total_gold() else RED
		_log(SimEvent.Type.NEXUS, winner, "Time limit reached - %s win on gold lead" % teams[winner].team.tag)

	var r := SimResult.new()
	r.match_seed = match_seed
	r.winner = winner
	r.duration = events[-1].time
	r.decided_by_time_limit = _time_limit
	r.draft = draft
	r.teams = teams
	r.events = events
	return r


# --------------------------------------------------------------------------- income

func _income_tick() -> void:
	if minute < 2:
		return
	for st in teams:
		for p in st.participants:
			p.gold += PASSIVE_GOLD
			# Lanes handle their own CS during laning (it depends on the matchup).
			if minute >= LANING_END or p.role == SimEnums.Role.JUNGLE:
				p.add_cs(_cs_per_minute(p) * rng.randf_range(0.85, 1.1))


func _cs_per_minute(p: SimParticipant) -> float:
	return _CS_PER_MIN[p.role] * (0.75 + p.player.laning / 200.0)


# --------------------------------------------------------------------------- laning phase

func _laning_tick() -> void:
	if minute < 2:
		return
	for lane in SimEnums.LANES:
		var b := _lane_group(BLUE, lane)
		var r := _lane_group(RED, lane)
		var p := SimMath.win_chance(_group_power(b, SimEnums.Context.LANE), _group_power(r, SimEnums.Context.LANE), 3.0)
		for x in b:
			x.add_cs(_cs_per_minute(x) * (0.8 + 0.4 * p) * rng.randf_range(0.9, 1.05))
		for x in r:
			x.add_cs(_cs_per_minute(x) * (0.8 + 0.4 * (1.0 - p)) * rng.randf_range(0.9, 1.05))
		var aggr := (_group_avg(b, "aggression") + _group_avg(r, "aggression")) / 2.0
		if rng.randf() < 0.035 * (aggr / 55.0):
			_lane_fight(b, r, p, lane)
	for side in [BLUE, RED]:
		_maybe_gank(side)
	if minute >= 9:
		_maybe_early_tower()


func _lane_fight(b: Array[SimParticipant], r: Array[SimParticipant], p_blue: float, lane: int) -> void:
	var blue_wins := rng.randf() < p_blue
	var w := b if blue_wins else r
	var l := r if blue_wins else b
	var where := "%s lane" % SimEnums.lane_name(lane)
	if rng.randf() < 0.15:
		var k1: SimParticipant = SimMath.pick(w, rng)
		var v1: SimParticipant = SimMath.pick(l, rng)
		_kill(k1, v1, [])
		_kill(v1, k1, [])
		_log(SimEvent.Type.KILL, -1, "Trade in %s: %s and %s take each other down" % [where, k1.label(), v1.label()])
		return
	var victim := _pick_victim(l)
	var killer := _pick_by_power(w, SimEnums.Context.LANE)
	_kill(killer, victim, _others(w, killer))
	var verb := "solo kills" if w.size() == 1 else "kills"
	_log(SimEvent.Type.KILL, killer.side, "%s %s %s in %s" % [killer.label(), verb, victim.label(), where])


func _maybe_gank(side: int) -> void:
	var st := teams[side]
	var foe := teams[1 - side]
	var jg := st.by_role[SimEnums.Role.JUNGLE]
	var chance := 0.10 + jg.player.game_sense / 1000.0 + jg.player.aggression / 1000.0
	if rng.randf() >= chance:
		return

	var lane: int = SimMath.pick(SimEnums.LANES, rng)
	var allies := _lane_group(side, lane)
	allies.append(jg)
	var enemies := _lane_group(1 - side, lane)
	var awareness := _group_avg(enemies, "game_sense")
	var enemy_jg := foe.by_role[SimEnums.Role.JUNGLE]
	var countered := rng.randf() < 0.08 + enemy_jg.player.game_sense / 600.0
	if countered:
		enemies.append(enemy_jg)

	var ap := _group_power(allies, SimEnums.Context.SKIRMISH)
	var ep := _group_power(enemies, SimEnums.Context.SKIRMISH)
	if not countered:
		ep *= 1.0 + awareness / 100.0 * 0.6  # good laners see it coming and back off
	var p := SimMath.win_chance(ap, ep, 3.0)
	var where := SimEnums.lane_name(lane)

	if rng.randf() < p:
		var count := 2 if (enemies.size() > 1 and rng.randf() < 0.3) else 1
		var victims := _pick_distinct(enemies, count)
		var names: Array[String] = []
		for v in victims:
			var k := _pick_by_power(allies, SimEnums.Context.SKIRMISH)
			_kill(k, v, _others(allies, k))
			names.append(v.label())
		var how := "a 2v2 skirmish" if countered else "a gank"
		_log(SimEvent.Type.GANK, side, "%s wins %s %s: %s down" % [jg.label(), how, where, ", ".join(names)])
	elif countered or rng.randf() < 0.3:
		var victim := jg if rng.randf() < 0.6 else _pick_victim(_others(allies, jg))
		var killer := _pick_by_power(enemies, SimEnums.Context.SKIRMISH)
		_kill(killer, victim, _others(enemies, killer))
		_log(SimEvent.Type.GANK, 1 - side, "%s's gank %s backfires - %s kills %s" % [jg.label(), where, killer.label(), victim.label()])


func _maybe_early_tower() -> void:
	for side in [BLUE, RED]:
		for lane in SimEnums.LANES:
			if teams[1 - side].towers[lane] != SimTeamState.TOWERS_PER_LANE:
				continue
			var lead := _group_gold(_lane_group(side, lane)) - _group_gold(_lane_group(1 - side, lane))
			if lead > 500.0 and rng.randf() < 0.12 * lead / 1000.0:
				_destroy_tower(side, lane)


# --------------------------------------------------------------------------- mid / late game

func _mid_late_tick() -> void:
	var aggr := (teams[BLUE].average("aggression") + teams[RED].average("aggression")) / 2.0
	var fight_chance := 0.15 + (minute - LANING_END) * 0.008 + (aggr - 50.0) / 400.0
	if rng.randf() < fight_chance:
		var w := _teamfight(SimMath.pick(_FIGHT_LOCATIONS, rng))
		_push(w, _last_fight_margin)
		return
	if rng.randf() < 0.3:
		_pickoff()
		return
	if rng.randf() < 0.35:
		_siege()


## Resolves a 5v5. Returns the winning side and sets _last_fight_margin.
func _teamfight(location: String) -> int:
	var bp := teams[BLUE].power(SimEnums.Context.TEAMFIGHT, minute)
	var rp := teams[RED].power(SimEnums.Context.TEAMFIGHT, minute)
	var expected_blue := SimMath.win_chance(bp, rp, FIGHT_SHARPNESS)
	# Execution variance: a fight on paper isn't the fight that happens.
	bp *= maxf(rng.randfn(1.0, FIGHT_NOISE), 0.5)
	rp *= maxf(rng.randfn(1.0, FIGHT_NOISE), 0.5)
	var w := BLUE if rng.randf() < SimMath.win_chance(bp, rp, FIGHT_SHARPNESS) else RED
	var l := 1 - w
	var expected := expected_blue if w == BLUE else 1.0 - expected_blue

	var loser_deaths := clampi(roundi(rng.randfn(1.3 + expected * 2.0, 1.0)), 1, 5)
	var winner_deaths := clampi(roundi(rng.randfn((1.0 - expected) * 2.0, 0.8)), 0, loser_deaths - 1)
	var star := _resolve_deaths(w, l, loser_deaths)
	_resolve_deaths(l, w, winner_deaths)
	_last_fight_margin = loser_deaths - winner_deaths

	var text := "%s win a teamfight %s (%d for %d)" % [teams[w].team.tag, location, loser_deaths, winner_deaths]
	if loser_deaths == 5:
		text += " - ACE!"
	if expected < 0.35:
		text += " - upset!"
	if star != null:
		text += " Standout: %s" % star.label()
	_log(SimEvent.Type.TEAMFIGHT, w, text)
	return w


## `killers_side` kills `count` members of the other side. Returns the participant with most kills.
func _resolve_deaths(killers_side: int, victims_side: int, count: int) -> SimParticipant:
	if count <= 0:
		return null
	var killers := teams[killers_side].participants
	var victims := _pick_distinct(teams[victims_side].participants, count)
	var tally: Dictionary[SimParticipant, int] = {}
	for v in victims:
		var k := _pick_by_power(killers, SimEnums.Context.TEAMFIGHT)
		var helpers: Array[SimParticipant] = []
		for other in killers:
			if other != k and rng.randf() < 0.6:
				helpers.append(other)
		_kill(k, v, helpers)
		tally[k] = tally.get(k, 0) + 1
	var best: SimParticipant = null
	for k in tally:
		if best == null or tally[k] > tally[best]:
			best = k
	return best


func _pickoff() -> void:
	var bm := teams[BLUE].power(SimEnums.Context.MACRO, minute)
	var rm := teams[RED].power(SimEnums.Context.MACRO, minute)
	var hunter_side := BLUE if rng.randf() < SimMath.win_chance(bm, rm, 3.0) else RED
	var hunters := _pick_distinct(teams[hunter_side].participants, rng.randi_range(1, 3))
	var target: SimParticipant = SimMath.pick(teams[1 - hunter_side].participants, rng)
	var hp := _group_power(hunters, SimEnums.Context.SKIRMISH)
	var tp := target.power(SimEnums.Context.SKIRMISH, minute) * (1.0 + target.player.game_sense / 100.0)
	if rng.randf() < SimMath.win_chance(hp, tp, 2.0):
		var k := _pick_by_power(hunters, SimEnums.Context.SKIRMISH)
		_kill(k, target, _others(hunters, k))
		_log(SimEvent.Type.KILL, hunter_side, "%s catches %s out of position" % [k.label(), target.label()])
		if rng.randf() < 0.4:
			_take_structure(hunter_side, false)
	elif rng.randf() < 0.35:
		var victim: SimParticipant = SimMath.pick(hunters, rng)
		_kill(target, victim, [])
		_log(SimEvent.Type.KILL, target.side, "%s outplays the collapse and kills %s" % [target.label(), victim.label()])


## The team with better macro/gold quietly takes a tower.
func _siege() -> void:
	var bm := teams[BLUE].power(SimEnums.Context.MACRO, minute)
	var rm := teams[RED].power(SimEnums.Context.MACRO, minute)
	var side := BLUE if rng.randf() < SimMath.win_chance(bm, rm, 4.0) else RED
	_take_structure(side, false)


## After a won fight, convert the advantage into structures.
func _push(side: int, margin: int) -> void:
	var n := 0
	if margin >= 1:
		n = 1
	if margin >= 2:
		n = 2
	if margin >= 4:
		n = 3
	if teams[side].has_baron(minute):
		n += 1
	for i in n:
		if winner != -1 or not _take_structure(side, true):
			return


# --------------------------------------------------------------------------- objectives

func _objective_tick() -> void:
	if not _dragon_soul_claimed and minute >= _next_dragon:
		_contest_dragon()
	if winner == -1 and minute >= _next_baron:
		_maybe_baron()


func _contest_dragon() -> void:
	var taker: int
	var fight_chance := 0.2 if minute < LANING_END else 0.5
	if rng.randf() < fight_chance:
		taker = _teamfight("around the dragon pit")
	else:
		var bm := teams[BLUE].power(SimEnums.Context.MACRO, minute)
		var rm := teams[RED].power(SimEnums.Context.MACRO, minute)
		taker = BLUE if rng.randf() < SimMath.win_chance(bm, rm, 3.0) else RED
	var st := teams[taker]
	st.dragons += 1
	_next_dragon = minute + DRAGON_RESPAWN
	var text := "%s secure a dragon (%d total)" % [st.team.tag, st.dragons]
	if st.has_soul():
		_dragon_soul_claimed = true
		text += " and claim the Dragon Soul!"
	_log(SimEvent.Type.DRAGON, taker, text)


func _maybe_baron() -> void:
	var bp := teams[BLUE].power(SimEnums.Context.TEAMFIGHT, minute)
	var rp := teams[RED].power(SimEnums.Context.TEAMFIGHT, minute)
	var p := SimMath.win_chance(bp, rp, 4.0)
	var attacker := BLUE if p >= 0.5 else RED
	var confidence := maxf(p, 1.0 - p)
	# Teams only start Baron when they feel ahead (or the game drags on).
	var start_chance := 0.08 + (confidence - 0.5) * 1.6 + maxf(minute - 30, 0) * 0.02
	if rng.randf() >= start_chance:
		return

	var taker := attacker
	var text := ""
	if rng.randf() < 0.55:
		taker = _teamfight("around Baron")
		if winner != -1:
			return
	else:
		var their_jg := teams[1 - attacker].by_role[SimEnums.Role.JUNGLE]
		if rng.randf() < 0.04 + their_jg.player.mechanics / 2000.0:
			taker = 1 - attacker
			text = " - STOLEN by %s!" % their_jg.label()

	var st := teams[taker]
	st.barons += 1
	st.baron_until = minute + BARON_DURATION
	_next_baron = minute + BARON_RESPAWN
	_log(SimEvent.Type.BARON, taker, "%s take Baron%s" % [st.team.tag, text])
	_push(taker, 1)


# --------------------------------------------------------------------------- structures

## Destroys the next sensible enemy structure. Returns false if nothing is reachable.
func _take_structure(attacker: int, allow_deep: bool) -> bool:
	var enemy := teams[1 - attacker]
	var options: Array = []
	var weights := PackedFloat32Array()
	for lane in SimEnums.LANES:
		var t: int = enemy.towers[lane]
		if t > 0:
			options.append(["tower", lane])
			weights.append(1.0 + (SimTeamState.TOWERS_PER_LANE - t) * 0.5)
		elif allow_deep and enemy.inhibitors[lane]:
			options.append(["inhib", lane])
			weights.append(2.5)
	if allow_deep and enemy.any_inhibitor_down():
		if enemy.nexus_towers > 0:
			options.append(["nexus_tower", -1])
			weights.append(3.0)
		else:
			options.append(["nexus", -1])
			weights.append(6.0)
	if options.is_empty():
		return false

	var choice: Array = SimMath.pick_weighted(options, weights, rng)
	match choice[0]:
		"tower":
			_destroy_tower(attacker, choice[1])
		"inhib":
			var lane: int = choice[1]
			enemy.inhibitors[lane] = false
			enemy.inhib_respawn_at[lane] = minute + INHIB_RESPAWN
			teams[attacker].inhibitors_destroyed += 1
			_team_gold(attacker, INHIB_GOLD)
			_log(SimEvent.Type.INHIBITOR, attacker, "%s destroy %s's %s inhibitor" % [teams[attacker].team.tag, enemy.team.tag, SimEnums.lane_name(lane)])
		"nexus_tower":
			enemy.nexus_towers -= 1
			teams[attacker].towers_destroyed += 1
			_team_gold(attacker, TOWER_GOLD)
			_log(SimEvent.Type.TOWER, attacker, "%s destroy a %s Nexus tower" % [teams[attacker].team.tag, enemy.team.tag])
		"nexus":
			enemy.nexus_alive = false
			winner = attacker
			_log(SimEvent.Type.NEXUS, attacker, "%s destroy the Nexus - VICTORY for %s!" % [teams[attacker].team.tag, teams[attacker].team.name])
	return true


func _destroy_tower(attacker: int, lane: int) -> void:
	var enemy := teams[1 - attacker]
	var tier_names := ["", "inhibitor", "inner", "outer"]
	var tier: String = tier_names[enemy.towers[lane]]
	enemy.towers[lane] -= 1
	teams[attacker].towers_destroyed += 1
	_team_gold(attacker, TOWER_GOLD)
	var text := "%s destroy %s's %s %s tower" % [teams[attacker].team.tag, enemy.team.tag, SimEnums.lane_name(lane), tier]
	if _total_towers_destroyed() == 1:
		text += " (first tower)"
	_log(SimEvent.Type.TOWER, attacker, text)


func _respawn_inhibitors() -> void:
	for st in teams:
		for lane in st.inhib_respawn_at.keys():
			if minute >= st.inhib_respawn_at[lane]:
				st.inhibitors[lane] = true
				st.inhib_respawn_at.erase(lane)
				_log(SimEvent.Type.INFO, st.side, "%s's %s inhibitor respawns" % [st.team.tag, SimEnums.lane_name(lane)])


func _total_towers_destroyed() -> int:
	return teams[BLUE].towers_destroyed + teams[RED].towers_destroyed


# --------------------------------------------------------------------------- helpers

func _kill(killer: SimParticipant, victim: SimParticipant, assisters: Array) -> void:
	killer.kills += 1
	killer.gold += KILL_GOLD
	victim.deaths += 1
	for a in assisters:
		a.assists += 1
		a.gold += ASSIST_GOLD / assisters.size()
	if not _first_blood:
		_first_blood = true
		killer.gold += FIRST_BLOOD_BONUS
		_log(SimEvent.Type.KILL, killer.side, "FIRST BLOOD: %s" % killer.label())


func _team_gold(side: int, amount_each: float) -> void:
	for p in teams[side].participants:
		p.gold += amount_each


func _lane_group(side: int, lane: int) -> Array[SimParticipant]:
	var st := teams[side]
	var out: Array[SimParticipant] = [st.by_role[lane]]
	if lane == SimEnums.Role.BOT:
		out.append(st.by_role[SimEnums.Role.SUPPORT])
	return out


func _group_power(group: Array[SimParticipant], ctx: int) -> float:
	var total := 0.0
	for p in group:
		total += p.power(ctx, minute) * teams[p.side].buff_multiplier(minute)
	return total


func _group_avg(group: Array[SimParticipant], attr: String) -> float:
	var total := 0.0
	for p in group:
		total += float(p.player.get(attr))
	return total / maxf(group.size(), 1)


func _group_gold(group: Array[SimParticipant]) -> float:
	var total := 0.0
	for p in group:
		total += p.gold
	return total


func _others(group: Array[SimParticipant], exclude: SimParticipant) -> Array[SimParticipant]:
	var out: Array[SimParticipant] = []
	for p in group:
		if p != exclude:
			out.append(p)
	return out


func _pick_distinct(group: Array[SimParticipant], count: int) -> Array[SimParticipant]:
	var copy: Array[SimParticipant] = group.duplicate()
	SimMath.shuffle(copy, rng)
	return copy.slice(0, mini(count, copy.size()))


## Stronger participants are more likely to land the kill.
func _pick_by_power(group: Array[SimParticipant], ctx: int) -> SimParticipant:
	var weights := PackedFloat32Array()
	for p in group:
		weights.append(pow(p.power(ctx, minute), 2.0))
	return SimMath.pick_weighted(group, weights, rng)


## Carries in a duo lane are focused more than supports.
func _pick_victim(group: Array[SimParticipant]) -> SimParticipant:
	var weights := PackedFloat32Array()
	for p in group:
		weights.append(0.4 if p.role == SimEnums.Role.SUPPORT else 0.6)
	return SimMath.pick_weighted(group, weights, rng)


func _log(type: int, side: int, text: String) -> void:
	_sub = minf(_sub + rng.randf_range(0.03, 0.2), 0.98)
	events.append(SimEvent.new(float(minute) + _sub if minute > 0 else 0.0, type, side, text))
