class_name SimTeamState
extends RefCounted
## One side's state during a match: participants, structures, objectives.

const TOWERS_PER_LANE := 3
const DRAGON_BUFF := 0.03
const SOUL_BUFF := 0.06
const BARON_BUFF := 0.12
const SOUL_DRAGONS := 4

var side: int
var team: SimTeam
var participants: Array[SimParticipant] = []
var by_role: Dictionary[int, SimParticipant] = {}

## lane -> towers still standing (3 = outer intact, 0 = lane open)
var towers: Dictionary[int, int] = {}
## lane -> inhibitor alive
var inhibitors: Dictionary[int, bool] = {}
## lane -> minute the inhibitor respawns
var inhib_respawn_at: Dictionary[int, float] = {}
var nexus_towers := 2
var nexus_alive := true

var dragons := 0
var barons := 0
var baron_until := -1.0
## Stats about what this team destroyed.
var towers_destroyed := 0
var inhibitors_destroyed := 0


func _init(p_side: int, p_team: SimTeam, draft: SimDraft, rng: RandomNumberGenerator) -> void:
	side = p_side
	team = p_team
	for role in SimEnums.ROLES:
		var p := SimParticipant.new(team.player_for(role), draft.champion_for(side, role), side, role, rng)
		participants.append(p)
		by_role[role] = p
	for lane in SimEnums.LANES:
		towers[lane] = TOWERS_PER_LANE
		inhibitors[lane] = true


func power(ctx: int, minute: float) -> float:
	var total := 0.0
	for p in participants:
		total += p.power(ctx, minute)
	return total * buff_multiplier(minute)


func buff_multiplier(minute: float) -> float:
	var m := 1.0 + dragons * DRAGON_BUFF
	if has_soul():
		m += SOUL_BUFF
	if has_baron(minute):
		m += BARON_BUFF
	return m


func has_soul() -> bool:
	return dragons >= SOUL_DRAGONS


func has_baron(minute: float) -> bool:
	return minute < baron_until


func any_inhibitor_down() -> bool:
	for lane in inhibitors:
		if not inhibitors[lane]:
			return true
	return false


func total_gold() -> float:
	var g := 0.0
	for p in participants:
		g += p.gold
	return g


func total_kills() -> int:
	var k := 0
	for p in participants:
		k += p.kills
	return k


func average(attr: String) -> float:
	var total := 0.0
	for p in participants:
		total += float(p.player.get(attr))
	return total / participants.size()


func display_name() -> String:
	return "%s [%s]" % [team.name, team.tag]
