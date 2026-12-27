class_name SimPlayer
extends RefCounted
## A pro player: persistent identity + attributes + champion pool.
## Attributes are 0-100. Nothing match-specific lives here (see SimParticipant).

var name: String
var age: int
var role: int = SimEnums.Role.MID

## Raw execution: last hitting, combos, dodging.
var mechanics: float = 50.0
## 1v1 / 2v2 lane phase: trading, wave control.
var laning: float = 50.0
## Positioning and target selection in 5v5 fights.
var teamfighting: float = 50.0
## Map awareness, rotations, objective calls (aka macro).
var game_sense: float = 50.0
## Low consistency = big swings in match-day form.
var consistency: float = 50.0
## How often they look for fights (more kills, more deaths).
var aggression: float = 50.0

## champion id -> mastery (0-100)
var champion_pool: Dictionary[String, float] = {}

const MASTERY_IN_ROLE := 35.0
const MASTERY_OFF_ROLE := 10.0

const _SYLLABLES := ["ka", "ri", "zen", "vo", "lu", "tor", "mi", "nax", "el", "sho", "ra", "dex",
	"qi", "ven", "o", "bri", "ty", "gar", "sol", "phi", "ju", "ark", "ne", "zo"]


static func create(p_name: String, p_age: int, p_role: int, attrs: Dictionary = {}) -> SimPlayer:
	var p := SimPlayer.new()
	p.name = p_name
	p.age = p_age
	p.role = p_role
	for key in attrs:
		if key in p:
			p.set(key, attrs[key])
	return p


## Random player for a role. `quality` is the average attribute (~40 amateur, ~80 star).
static func generate(rng: RandomNumberGenerator, p_role: int, db: SimChampionDB, quality: float = 60.0) -> SimPlayer:
	var p := SimPlayer.new()
	p.name = random_handle(rng)
	p.age = rng.randi_range(17, 27)
	p.role = p_role
	p.mechanics = _roll(rng, quality)
	p.laning = _roll(rng, quality)
	p.teamfighting = _roll(rng, quality)
	p.game_sense = _roll(rng, quality)
	p.consistency = _roll(rng, quality)
	p.aggression = clampf(rng.randfn(55.0, 15.0), 10.0, 95.0)

	var options := db.for_role(p_role)
	SimMath.shuffle(options, rng)
	var pool_size := mini(rng.randi_range(3, 5), options.size())
	for i in pool_size:
		p.champion_pool[options[i].id] = rng.randf_range(60.0, 98.0)
	return p


static func _roll(rng: RandomNumberGenerator, quality: float) -> float:
	return clampf(round(rng.randfn(quality, 8.0)), 20.0, 99.0)


static func random_handle(rng: RandomNumberGenerator) -> String:
	var s := ""
	for i in rng.randi_range(2, 3):
		s += SimMath.pick(_SYLLABLES, rng)
	return s.capitalize().replace(" ", "")


## Effective skill (0-100) for a situation, before champion/form/gold modifiers.
func skill(ctx: int) -> float:
	match ctx:
		SimEnums.Context.LANE:
			return mechanics * 0.45 + laning * 0.45 + game_sense * 0.10
		SimEnums.Context.SKIRMISH:
			return mechanics * 0.6 + game_sense * 0.4
		SimEnums.Context.TEAMFIGHT:
			return teamfighting * 0.4 + mechanics * 0.35 + game_sense * 0.25
		SimEnums.Context.MACRO:
			return game_sense * 0.8 + teamfighting * 0.2
	return overall()


func overall() -> float:
	return (mechanics + laning + teamfighting + game_sense + consistency) / 5.0


func mastery_on(champion: SimChampion) -> float:
	if champion_pool.has(champion.id):
		return champion_pool[champion.id]
	return MASTERY_IN_ROLE if champion.can_play(role) else MASTERY_OFF_ROLE


func describe() -> String:
	return "%s (%s, %d) OVR %d  MEC %d LAN %d TF %d GS %d CON %d AGG %d" % [
		name, SimEnums.role_name(role), age, round(overall()),
		mechanics, laning, teamfighting, game_sense, consistency, aggression]
