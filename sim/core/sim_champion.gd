class_name SimChampion
extends RefCounted
## Static definition of a champion. Loaded from data/champions.json.
## All ratings are 1-10. They become multipliers around 1.0 (see _to_mult).

var id: String
var name: String
var archetype: int = SimEnums.Archetype.FIGHTER
var roles: Array[int] = []

## Power curve: strength early (~0 min), mid (~20 min) and late (35+ min).
var early: float = 5.0
var mid: float = 5.0
var late: float = 5.0

## Strength per situation.
var laning: float = 5.0
var skirmish: float = 5.0
var teamfight: float = 5.0

## How much player mastery matters on this champion (high = punishes low mastery).
var difficulty: float = 5.0


static func from_dict(d: Dictionary) -> SimChampion:
	var c := SimChampion.new()
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", c.id.capitalize()))
	c.archetype = SimEnums.archetype_from_string(str(d.get("archetype", "FIGHTER")))
	for r in d.get("roles", []):
		var role := SimEnums.role_from_string(str(r))
		if role >= 0:
			c.roles.append(role)
	c.early = float(d.get("early", 5))
	c.mid = float(d.get("mid", 5))
	c.late = float(d.get("late", 5))
	c.laning = float(d.get("laning", 5))
	c.skirmish = float(d.get("skirmish", 5))
	c.teamfight = float(d.get("teamfight", 5))
	c.difficulty = float(d.get("difficulty", 5))
	return c


func can_play(role: int) -> bool:
	return roles.has(role)


## Multiplier from the power curve at a given game minute.
func power_at(minute: float) -> float:
	var v: float
	if minute <= 20.0:
		v = lerpf(early, mid, minute / 20.0)
	elif minute <= 35.0:
		v = lerpf(mid, late, (minute - 20.0) / 15.0)
	else:
		v = late
	return _to_mult(v)


## Multiplier for how good the champion is in a given situation.
func context_rating(ctx: int) -> float:
	match ctx:
		SimEnums.Context.LANE: return _to_mult(laning)
		SimEnums.Context.SKIRMISH: return _to_mult(skirmish)
		SimEnums.Context.TEAMFIGHT: return _to_mult(teamfight)
	return 1.0


## 1 -> 0.88, 5 -> 1.0, 10 -> 1.15
static func _to_mult(v: float) -> float:
	return 0.85 + v * 0.03
