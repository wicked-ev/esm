class_name SimTeam
extends RefCounted
## A roster of five players, one per role.

var name: String
var tag: String
var roster: Dictionary[int, SimPlayer] = {}

const _ADJECTIVES := ["Crimson", "Iron", "Silent", "Neon", "Royal", "Frost", "Obsidian",
	"Golden", "Storm", "Wild", "Lunar", "Ember", "Azure", "Hollow"]
const _NOUNS := ["Foxes", "Wolves", "Ravens", "Titans", "Vipers", "Comets", "Knights",
	"Phantoms", "Owls", "Hydras", "Lancers", "Sentinels", "Rams", "Herons"]


static func create(p_name: String, p_tag: String, players: Array[SimPlayer]) -> SimTeam:
	var t := SimTeam.new()
	t.name = p_name
	t.tag = p_tag
	for p in players:
		t.roster[p.role] = p
	return t


static func generate(rng: RandomNumberGenerator, db: SimChampionDB, quality: float = 60.0, p_name: String = "") -> SimTeam:
	var t := SimTeam.new()
	if p_name.is_empty():
		p_name = "%s %s" % [SimMath.pick(_ADJECTIVES, rng), SimMath.pick(_NOUNS, rng)]
	t.name = p_name
	var words := p_name.split(" ", false)
	t.tag = ""
	for w in words:
		t.tag += w.substr(0, 1).to_upper()
	if t.tag.length() < 2:
		t.tag = p_name.substr(0, 3).to_upper()
	for role in SimEnums.ROLES:
		t.roster[role] = SimPlayer.generate(rng, role, db, quality)
	return t


func player_for(role: int) -> SimPlayer:
	return roster.get(role)


func is_complete() -> bool:
	for role in SimEnums.ROLES:
		if not roster.has(role):
			return false
	return true


func overall() -> float:
	var total := 0.0
	for p in roster.values():
		total += p.overall()
	return total / maxf(roster.size(), 1)
