class_name SimParticipant
extends RefCounted
## A player + champion inside one match, with live stats.

## Added to raw skill so attribute gaps don't dominate (higher = more upsets).
const SKILL_BASELINE := 60.0

var player: SimPlayer
var champion: SimChampion
var side: int
var role: int
## Match-day form in skill points (rolled from consistency).
var form: float = 0.0
var mastery: float = 0.0

var kills := 0
var deaths := 0
var assists := 0
var cs := 0.0
var gold := 500.0


func _init(p_player: SimPlayer, p_champion: SimChampion, p_side: int, p_role: int, rng: RandomNumberGenerator) -> void:
	player = p_player
	champion = p_champion
	side = p_side
	role = p_role
	mastery = player.mastery_on(champion)
	form = rng.randfn(0.0, (100.0 - player.consistency) / 8.0)


## Overall strength for a situation at a given minute. Only meaningful relative to other powers.
func power(ctx: int, minute: float) -> float:
	var s := maxf(player.skill(ctx) + form + mastery_modifier(), 5.0) + SKILL_BASELINE
	return s * champion.power_at(minute) * champion.context_rating(ctx) * gold_factor()


## Mastery 70 is neutral; harder champions swing further either way.
func mastery_modifier() -> float:
	return (mastery - 70.0) * 0.1 * (0.5 + champion.difficulty / 10.0)


## Items: gold makes you stronger.
func gold_factor() -> float:
	return 1.0 + gold / 10000.0


func add_cs(amount: float) -> void:
	cs += amount
	gold += amount * 20.0


func label() -> String:
	return "%s (%s)" % [player.name, champion.name]


func kda() -> String:
	return "%d/%d/%d" % [kills, deaths, assists]
